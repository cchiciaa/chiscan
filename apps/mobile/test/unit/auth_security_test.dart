import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:chiscan_mobile/models/auth_models.dart';
import 'package:chiscan_mobile/providers/auth_provider.dart';
import 'package:chiscan_mobile/repositories/auth_repository.dart';
import 'package:chiscan_mobile/repositories/profile_repository.dart';
import 'package:chiscan_mobile/services/app_logger.dart';
import 'package:chiscan_mobile/services/auth_api_client.dart';
import 'package:chiscan_mobile/services/bill_session_api_client.dart';
import 'package:chiscan_mobile/services/token_service.dart';
import 'package:chiscan_mobile/validators/auth_validator.dart';

void main() {
  group('TokenService & Password Security', () {
    test('password hashing menghasilkan salt unik dan memverifikasi sandi benar',
        () {
      final tokenService = TokenService();
      final salt1 = tokenService.generateSalt();
      final salt2 = tokenService.generateSalt();
      expect(salt1, isNot(equals(salt2)));

      final hash = tokenService.hashPassword('ChiScan123', salt1);
      expect(hash, isNot('ChiScan123'));
      expect(tokenService.verifyPassword('ChiScan123', salt1, hash), isTrue);
      expect(tokenService.verifyPassword('Salah123', salt1, hash), isFalse);
      expect(tokenService.verifyPassword('ChiScan123', salt2, hash), isFalse);
    });

    test('access token tervalidasi, menolak modifikasi, dan menolak kadaluarsa',
        () {
      final tokenService = TokenService(signingKey: 'test-signing-key');
      const user = AuthUser(
        id: 'u-1',
        name: 'Nadia',
        email: 'nadia@chiscan.app',
      );
      final issuedAt = DateTime.utc(2026, 12, 11, 10, 0, 0);
      final token = tokenService.issueAccessToken(
        user: user,
        issuedAt: issuedAt,
        ttl: const Duration(hours: 2),
      );

      expect(
        tokenService.verifyAccessToken(
          token,
          now: issuedAt.add(const Duration(minutes: 30)),
        ),
        isTrue,
      );
      expect(
        tokenService.verifyAccessToken(
          token,
          now: issuedAt.add(const Duration(hours: 3)),
        ),
        isFalse,
      );

      final parts = token.split('.');
      final tampered = '${parts[0]}.${parts[1]}.tamperedSignature';
      expect(
        tokenService.verifyAccessToken(tampered, now: issuedAt),
        isFalse,
      );
    });
  });

  group('Auth Validators', () {
    test('validasi nama, email, sandi login, sandi daftar, dan konfirmasi', () {
      expect(validateAuthName(''), isNotNull);
      expect(validateAuthName('Al'), isNotNull);
      expect(validateAuthName('Nadia'), isNull);

      expect(validateAuthEmail(''), isNotNull);
      expect(validateAuthEmail('bukan-email'), isNotNull);
      expect(validateAuthEmail('nadia@chiscan.app'), isNull);

      expect(validateLoginPassword(''), isNotNull);
      expect(validateLoginPassword('1234567'), isNotNull);
      expect(validateLoginPassword('ChiScan123'), isNull);

      expect(validateRegisterPassword('abcdefgh'), isNotNull);
      expect(validateRegisterPassword('12345678'), isNotNull);
      expect(validateRegisterPassword('ChiScan123'), isNull);

      expect(validateConfirmPassword('', 'ChiScan123'), isNotNull);
      expect(validateConfirmPassword('Beda1234', 'ChiScan123'), isNotNull);
      expect(validateConfirmPassword('ChiScan123', 'ChiScan123'), isNull);

      expect(validateAccessTokenInput(''), isNotNull);
      expect(validateAccessTokenInput('hanya-dua.bagian'), isNotNull);
      expect(validateAccessTokenInput('a.b.c'), isNull);
    });
  });

  group('LocalAuthRepository Security & Persistence', () {
    test('login demo, daftar akun baru, duplikasi email, refresh, dan logout',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      var now = DateTime.utc(2026, 12, 11, 9, 0, 0);
      final repo = LocalAuthRepository(prefs, TokenService(), () => now);

      expect(await repo.restoreSession(), isNull);

      final demoSession = await repo.login(
        email: 'nadia@chiscan.app',
        password: 'ChiScan123',
      );
      expect(demoSession.user.email, 'nadia@chiscan.app');
      expect((await repo.restoreSession())?.accessToken, demoSession.accessToken);

      final refreshed = await repo.refreshSession(demoSession);
      expect(refreshed.refreshToken, isNot(demoSession.refreshToken));

      await repo.logout();
      expect(await repo.restoreSession(), isNull);

      final registered = await repo.register(
        name: 'Budi Santoso',
        email: 'budi@chiscan.app',
        password: 'Password1',
      );
      expect(registered.user.name, 'Budi Santoso');

      await expectLater(
        () => repo.register(
          name: 'Budi Duplikat',
          email: 'BUDI@chiscan.app',
          password: 'Password1',
        ),
        throwsA(
          isA<AuthException>().having((e) => e.code, 'code', 'email_exists'),
        ),
      );
    });

    test('sesi kadaluarsa atau rusak otomatis dihapus saat restoreSession',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      var now = DateTime.utc(2026, 12, 11, 9, 0, 0);
      final repo = LocalAuthRepository(prefs, TokenService(), () => now);

      await repo.login(email: 'nadia@chiscan.app', password: 'ChiScan123');
      now = now.add(const Duration(hours: 25));

      expect(await repo.restoreSession(), isNull);
      expect(prefs.getString(LocalAuthRepository.sessionStorageKey), isNull);

      await prefs.setString(
        LocalAuthRepository.sessionStorageKey,
        '{"broken_json',
      );
      expect(await repo.restoreSession(), isNull);
      expect(prefs.getString(LocalAuthRepository.sessionStorageKey), isNull);
    });

    test('rate limit mengunci login sementara setelah 5 percobaan gagal',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      var now = DateTime.utc(2026, 12, 11, 9, 0, 0);
      final repo = LocalAuthRepository(prefs, TokenService(), () => now);

      for (var i = 0; i < 4; i++) {
        await expectLater(
          () => repo.login(email: 'nadia@chiscan.app', password: 'Salah$i'),
          throwsA(
            isA<AuthException>()
                .having((e) => e.code, 'code', 'invalid_credentials'),
          ),
        );
      }

      await expectLater(
        () => repo.login(email: 'nadia@chiscan.app', password: 'Salah4'),
        throwsA(
          isA<AuthException>().having((e) => e.code, 'code', 'rate_limited'),
        ),
      );

      await expectLater(
        () => repo.login(email: 'nadia@chiscan.app', password: 'ChiScan123'),
        throwsA(
          isA<AuthException>().having((e) => e.code, 'code', 'rate_limited'),
        ),
      );

      now = now.add(const Duration(seconds: 31));
      final recovered =
          await repo.login(email: 'nadia@chiscan.app', password: 'ChiScan123');
      expect(recovered.user.email, 'nadia@chiscan.app');
    });

    test('loginWithToken menerima token valid dan menolak token palsu/kadaluarsa',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      var now = DateTime.utc(2026, 12, 11, 9, 0, 0);
      final tokenService = TokenService();
      final repo = LocalAuthRepository(prefs, tokenService, () => now);

      final validToken = tokenService.issueAccessToken(
        user: const AuthUser(
          id: 'user-default-1',
          name: 'Nadia Pratama',
          email: 'nadia@chiscan.app',
        ),
        issuedAt: now,
        ttl: const Duration(hours: 2),
      );

      final session = await repo.loginWithToken(accessToken: validToken);
      expect(session.user.email, 'nadia@chiscan.app');
      expect((await repo.restoreSession())?.accessToken, validToken);

      await expectLater(
        () => repo.loginWithToken(accessToken: '${validToken}x'),
        throwsA(
          isA<AuthException>().having((e) => e.code, 'code', 'invalid_token'),
        ),
      );

      now = now.add(const Duration(hours: 3));
      await expectLater(
        () => repo.loginWithToken(accessToken: validToken),
        throwsA(
          isA<AuthException>().having((e) => e.code, 'code', 'invalid_token'),
        ),
      );
    });

    test('umur token (TTL) kustom kedaluwarsa sesuai durasi dan diperpanjang saat refresh',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      var now = DateTime.utc(2026, 12, 11, 9, 0, 0);
      final repo = LocalAuthRepository(prefs, TokenService(), () => now);

      final shortSession = await repo.login(
        email: 'nadia@chiscan.app',
        password: 'ChiScan123',
        tokenTtl: const Duration(minutes: 1),
      );
      expect(shortSession.remainingLifetimeAt(now), const Duration(minutes: 1));

      now = now.add(const Duration(seconds: 30));
      expect(shortSession.isExpiredAt(now), isFalse);
      expect(await repo.restoreSession(), isNotNull);

      now = now.add(const Duration(seconds: 31));
      expect(shortSession.isExpiredAt(now), isTrue);
      expect(await repo.restoreSession(), isNull);

      final refreshed = await repo.refreshSession(
        shortSession,
        tokenTtl: const Duration(minutes: 5),
      );
      expect(refreshed.isExpiredAt(now), isFalse);
      expect(refreshed.remainingLifetimeAt(now), const Duration(minutes: 5));
    });
  });

  group('AuthApiClient & Bearer Authorization Header', () {
    test('AuthApiClient memproses login, register, refresh, dan logout Bearer',
        () async {
      final sessionJson = {
        'user': {
          'id': 'api-user-1',
          'name': 'Nadia',
          'email': 'nadia@chiscan.app',
        },
        'accessToken': 'header.payload.signature',
        'refreshToken': 'refresh-123',
        'expiresAt': '2026-12-12T09:00:00.000Z',
      };

      final client = MockClient((request) async {
        if (request.url.path == '/api/auth/login') {
          expect(request.method, 'POST');
          return http.Response(jsonEncode(sessionJson), 200);
        }
        if (request.url.path == '/api/auth/register') {
          expect(request.method, 'POST');
          return http.Response(jsonEncode(sessionJson), 201);
        }
        if (request.url.path == '/api/auth/refresh') {
          expect(request.method, 'POST');
          return http.Response(jsonEncode(sessionJson), 200);
        }
        if (request.url.path == '/api/auth/logout') {
          expect(request.headers['Authorization'],
              'Bearer header.payload.signature');
          return http.Response('', 204);
        }
        if (request.url.path == '/api/auth/verify-token') {
          expect(request.method, 'POST');
          expect(request.headers['Authorization'],
              'Bearer header.payload.signature');
          return http.Response(jsonEncode(sessionJson), 200);
        }
        return http.Response('Not found', 404);
      });

      final apiClient =
          AuthApiClient(client: client, baseUrl: 'http://example.com/api');

      final loggedIn = await apiClient.login(
        email: 'nadia@chiscan.app',
        password: 'ChiScan123',
      );
      expect(loggedIn.accessToken, 'header.payload.signature');

      final registered = await apiClient.register(
        name: 'Nadia',
        email: 'nadia@chiscan.app',
        password: 'ChiScan123',
      );
      expect(registered.user.id, 'api-user-1');

      final refreshed =
          await apiClient.refreshToken(refreshToken: 'refresh-123');
      expect(refreshed.refreshToken, 'refresh-123');

      final verified =
          await apiClient.verifyToken(accessToken: loggedIn.accessToken);
      expect(verified.user.email, 'nadia@chiscan.app');

      await apiClient.logout(accessToken: loggedIn.accessToken);
    });

    test('AuthApiClient melempar ApiException pada HTTP error, JSON rusak, dan timeout',
        () async {
      final errorClient = MockClient(
        (_) async => http.Response('{"message":"Unauthorized"}', 401),
      );
      final errorApi =
          AuthApiClient(client: errorClient, baseUrl: 'http://example.com/api');
      await expectLater(
        () => errorApi.login(email: 'a@b.com', password: 'Password1'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 401)
              .having((e) => e.isUnauthorized, 'isUnauthorized', isTrue),
        ),
      );

      final badJsonClient =
          MockClient((_) async => http.Response('{invalid', 200));
      final badJsonApi = AuthApiClient(
          client: badJsonClient, baseUrl: 'http://example.com/api');
      await expectLater(
        () => badJsonApi.login(email: 'a@b.com', password: 'Password1'),
        throwsA(isA<ApiException>()),
      );

      final timeoutClient =
          MockClient((_) => Completer<http.Response>().future);
      final timeoutApi = AuthApiClient(
        client: timeoutClient,
        baseUrl: 'http://example.com/api',
        timeout: const Duration(milliseconds: 20),
      );
      await expectLater(
        () => timeoutApi.login(email: 'a@b.com', password: 'Password1'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.message, 'message', 'Request timed out.'),
        ),
      );
    });

    test('BillSessionApiClient & ApiProfileRepository menyertakan Bearer token',
        () async {
      final mockClient = MockClient((request) async {
        expect(request.headers['Authorization'], 'Bearer token-rahasia-123');
        if (request.url.path == '/api/sessions') {
          return http.Response('[]', 200);
        }
        return http.Response(
          jsonEncode({
            'id': 'u-1',
            'name': 'Nadia',
            'email': 'nadia@chiscan.app',
            'phoneNumber': '081234567890',
            'bankName': 'BCA',
            'accountNumber': '8830123456',
          }),
          200,
        );
      });

      final sessionApi = BillSessionApiClient(
        client: mockClient,
        baseUrl: 'http://example.com/api',
        tokenProvider: () => 'token-rahasia-123',
      );
      final profileApi = ApiProfileRepository(
        client: mockClient,
        baseUrl: 'http://example.com/api',
        tokenProvider: () => 'token-rahasia-123',
      );

      expect(await sessionApi.getSessions(), isEmpty);
      expect((await profileApi.fetchProfile()).name, 'Nadia');
    });

    test('requireValidToken menolak request API dengan 401 jika token kosong atau kedaluwarsa',
        () async {
      var httpCalled = false;
      final mockClient = MockClient((request) async {
        httpCalled = true;
        return http.Response('[]', 200);
      });

      String? activeToken;
      var expired = false;

      final guardedSessionApi = BillSessionApiClient(
        client: mockClient,
        baseUrl: 'http://example.com/api',
        tokenProvider: () => activeToken,
        requireValidToken: true,
        isTokenExpired: () => expired,
      );
      final guardedProfileApi = ApiProfileRepository(
        client: mockClient,
        baseUrl: 'http://example.com/api',
        tokenProvider: () => activeToken,
        requireValidToken: true,
        isTokenExpired: () => expired,
      );

      await expectLater(
        () => guardedSessionApi.getSessions(),
        throwsA(isA<ApiException>().having((e) => e.isUnauthorized, '401', true)),
      );
      await expectLater(
        () => guardedProfileApi.fetchProfile(),
        throwsA(isA<ApiException>().having((e) => e.isUnauthorized, '401', true)),
      );
      expect(httpCalled, isFalse);

      activeToken = 'valid-token';
      expired = true;
      await expectLater(
        () => guardedSessionApi.getSessions(),
        throwsA(isA<ApiException>().having((e) => e.isUnauthorized, '401', true)),
      );
      expect(httpCalled, isFalse);

      expired = false;
      expect(await guardedSessionApi.getSessions(), isEmpty);
      expect(httpCalled, isTrue);
    });

    test('AuthNotifier.ensureValidSessionForAction mengizinkan token aktif dan menolak token kedaluwarsa',
        () async {
      final activeContainer = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            InMemoryAuthRepository(
              initialSession: AuthSession(
                user: const AuthUser(
                  id: 'u-1',
                  name: 'Nadia',
                  email: 'nadia@chiscan.app',
                ),
                accessToken: 'tok-active',
                refreshToken: 'ref-1',
                expiresAt: DateTime.now().add(const Duration(minutes: 10)),
              ),
            ),
          ),
        ],
      );
      addTearDown(activeContainer.dispose);
      await activeContainer.read(authProvider.future);
      expect(
        activeContainer.read(authProvider.notifier).ensureValidSessionForAction(),
        'tok-active',
      );

      final expiredContainer = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            InMemoryAuthRepository(
              initialSession: AuthSession(
                user: const AuthUser(
                  id: 'u-1',
                  name: 'Nadia',
                  email: 'nadia@chiscan.app',
                ),
                accessToken: 'tok-expired',
                refreshToken: 'ref-2',
                expiresAt: DateTime.now().subtract(const Duration(minutes: 1)),
              ),
            ),
          ),
        ],
      );
      addTearDown(expiredContainer.dispose);
      await expiredContainer.read(authProvider.future);
      expect(
        () => expiredContainer
            .read(authProvider.notifier)
            .ensureValidSessionForAction(),
        throwsA(
          isA<AuthException>().having((e) => e.code, 'code', 'token_expired'),
        ),
      );
    });
  });

  group('AppLogger Redaction', () {
    test('AppLogger.sanitize menyensor Bearer token, password, email, dan angka panjang',
        () {
      const raw =
          'Auth error Bearer abc.def.ghi password=Rahasia123 email nadia@chiscan.app rek 8830123456';
      final cleaned = AppLogger.sanitize(raw);

      expect(cleaned, isNot(contains('abc.def.ghi')));
      expect(cleaned, isNot(contains('Rahasia123')));
      expect(cleaned, isNot(contains('nadia@chiscan.app')));
      expect(cleaned, isNot(contains('8830123456')));
      expect(cleaned, contains('Bearer [REDACTED]'));
      expect(cleaned, contains('password=[REDACTED]'));
      expect(cleaned, contains('[REDACTED_EMAIL]'));
      expect(cleaned, contains('[REDACTED_NUMBER]'));
    });
  });
}
