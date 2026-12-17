import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chiscan_mobile/app.dart';
import 'package:chiscan_mobile/models/auth_models.dart';
import 'package:chiscan_mobile/models/bill_session.dart';
import 'package:chiscan_mobile/models/user_profile.dart';
import 'package:chiscan_mobile/providers/auth_provider.dart';
import 'package:chiscan_mobile/providers/bill_session_provider.dart';
import 'package:chiscan_mobile/providers/profile_provider.dart';
import 'package:chiscan_mobile/repositories/auth_repository.dart';
import 'package:chiscan_mobile/repositories/bill_session_repository.dart';
import 'package:chiscan_mobile/repositories/profile_repository.dart';
import 'package:chiscan_mobile/screens/login_screen.dart';
import 'package:chiscan_mobile/screens/profile_screen.dart';
import 'package:chiscan_mobile/services/token_service.dart';

void main() {
  Widget buildApp({
    required AuthRepository authRepo,
    BillSessionRepository? sessionRepo,
    ProfileRepository? profileRepo,
  }) {
    return ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(authRepo),
        billSessionRepositoryProvider
            .overrideWithValue(sessionRepo ?? InMemoryBillSessionRepository()),
        profileRepositoryProvider
            .overrideWithValue(profileRepo ?? InMemoryProfileRepository()),
      ],
      child: const ChiScanApp(),
    );
  }

  testWidgets('ChiScanApp menampilkan LoginScreen saat belum login',
      (tester) async {
    await tester.pumpWidget(buildApp(authRepo: InMemoryAuthRepository()));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('ChiScan'), findsOneWidget);
    expect(find.byKey(const Key('auth-submit-button')), findsOneWidget);
  });

  testWidgets('LoginScreen memvalidasi input kosong dan sandi lemah saat daftar',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(InMemoryAuthRepository()),
        ],
        child: const MaterialApp(home: LoginScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('auth-submit-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('auth-submit-button')));
    await tester.pumpAndSettle();

    expect(find.text('Alamat email wajib diisi.'), findsOneWidget);
    expect(find.text('Kata sandi wajib diisi.'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('auth-mode-register')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('auth-mode-register')));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const Key('auth-name-field')), 'Nadia Pratama');
    await tester.enterText(
        find.byKey(const Key('auth-email-field')), 'nadia@baru.app');
    await tester.enterText(
        find.byKey(const Key('auth-password-field')), 'hanyaHuruf');
    await tester.enterText(
        find.byKey(const Key('auth-confirm-password-field')), 'beda');
    await tester.ensureVisible(find.byKey(const Key('auth-submit-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('auth-submit-button')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('auth-password-field')));
    await tester.pumpAndSettle();
    expect(find.text('Kata sandi harus mengandung huruf dan angka.'),
        findsOneWidget);
    await tester
        .ensureVisible(find.byKey(const Key('auth-confirm-password-field')));
    await tester.pumpAndSettle();
    expect(find.text('Konfirmasi kata sandi tidak cocok.'), findsOneWidget);
  });

  testWidgets('LoginScreen mencegah double tap saat proses login berlangsung',
      (tester) async {
    final completer = Completer<AuthSession>();
    final authRepo = InMemoryAuthRepository(submitCompleter: completer);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepo),
        ],
        child: const MaterialApp(home: LoginScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('demo-account-chip')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('auth-submit-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('auth-submit-button')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('auth-submit-button')));

    expect(authRepo.loginCount, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    completer.complete(
      AuthSession(
        user: AuthUser(
          id: UserProfile.defaultUserId,
          name: UserProfile.defaultProfile.name,
          email: UserProfile.defaultProfile.email,
        ),
        accessToken: 'tok-1234567890',
        refreshToken: 'ref-123',
        expiresAt: DateTime.now().add(const Duration(hours: 24)),
      ),
    );
    await tester.pumpAndSettle();
  });

  testWidgets(
      'Alur login sukses masuk ke DashboardScreen dan logout kembali ke LoginScreen',
      (tester) async {
    final authRepo = InMemoryAuthRepository();
    await tester.pumpWidget(buildApp(authRepo: authRepo));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const Key('auth-email-field')), 'nadia@chiscan.app');
    await tester.enterText(
        find.byKey(const Key('auth-password-field')), 'salah1234');
    await tester.ensureVisible(find.byKey(const Key('auth-submit-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('auth-submit-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('auth-error-banner')), findsOneWidget);

    await tester.tap(find.byKey(const Key('demo-account-chip')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('auth-submit-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('auth-submit-button')));
    await tester.pumpAndSettle();

    expect(find.text('Sesi Tagihan'), findsOneWidget);
    expect(find.byKey(const Key('logout-button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('logout-button')));
    await tester.pumpAndSettle();
    expect(find.text('Keluar dari Akun?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-logout-button')));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(authRepo.logoutCount, 1);
  });

  testWidgets(
      'LoginScreen dan ProfileScreen kartu keamanan bebas overflow di layar 320px & 1024px',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final tokenService = TokenService();
    final validToken = tokenService.issueAccessToken(
      user: const AuthUser(
        id: 'u-1',
        name: 'Nadia Pratama',
        email: 'nadia@chiscan.app',
      ),
    );
    final authRepo = InMemoryAuthRepository(
      initialSession: AuthSession(
        user: const AuthUser(
          id: 'u-1',
          name: 'Nadia Pratama',
          email: 'nadia@chiscan.app',
        ),
        accessToken: validToken,
        refreshToken: 'refresh-1',
        expiresAt: DateTime.now().add(const Duration(hours: 24)),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('login-320'),
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepo),
        ],
        child: const MaterialApp(home: LoginScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('profile-320'),
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepo),
          profileRepositoryProvider
              .overrideWithValue(InMemoryProfileRepository()),
        ],
        child: const MaterialApp(home: ProfileScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('profile-security-card')));
    await tester.pumpAndSettle();
    expect(find.text('Token Aktif'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('copy-token-button')));
    await tester.pumpAndSettle();
    expect(find.text('Token akses disalin ke clipboard.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('verify-token-button')));
    await tester.pumpAndSettle();
    expect(find.text('Token HS256 valid dan masih aktif.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('refresh-token-button')));
    await tester.pumpAndSettle();
    expect(find.text('Token sesi berhasil diperbarui.'), findsOneWidget);

    tester.view.physicalSize = const Size(1024, 768);
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('login-1024'),
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepo),
        ],
        child: const MaterialApp(home: LoginScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Mode Masuk Token memvalidasi format, menolak token palsu, dan berhasil masuk dengan token demo',
      (tester) async {
    final authRepo = InMemoryAuthRepository();
    await tester.pumpWidget(buildApp(authRepo: authRepo));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('auth-mode-token')));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const Key('auth-token-field')), 'token-tidak-valid');
    await tester.ensureVisible(find.byKey(const Key('auth-submit-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('auth-submit-button')));
    await tester.pumpAndSettle();
    expect(
      find.text('Format token tidak valid (harus terdiri dari 3 bagian).'),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const Key('auth-token-field')),
      'aaa.bbb.ccc',
    );
    await tester.ensureVisible(find.byKey(const Key('auth-submit-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('auth-submit-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('auth-error-banner')), findsOneWidget);

    await tester.tap(find.byKey(const Key('generate-demo-token-chip')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('auth-submit-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('auth-submit-button')));
    await tester.pumpAndSettle();

    expect(find.text('Sesi Tagihan'), findsOneWidget);
  });

  testWidgets(
      'Pemilihan umur token (1 Menit) tampil di Dashboard dan token kedaluwarsa mengunci aksi hingga diperbarui',
      (tester) async {
    final authRepo = InMemoryAuthRepository();
    await tester.pumpWidget(buildApp(authRepo: authRepo));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('demo-account-chip')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('ttl-1m')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ttl-1m')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('auth-submit-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('auth-submit-button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dashboard-token-status-card')), findsOneWidget);
    expect(find.textContaining('Token API aktif'), findsOneWidget);

    final expiredAuthRepo = InMemoryAuthRepository(
      initialSession: AuthSession(
        user: AuthUser(
          id: UserProfile.defaultUserId,
          name: UserProfile.defaultProfile.name,
          email: UserProfile.defaultProfile.email,
        ),
        accessToken: 'expired.access.token',
        refreshToken: 'ref-expired',
        expiresAt: DateTime.now().subtract(const Duration(minutes: 2)),
      ),
    );
    final sessionRepo = InMemoryBillSessionRepository(
      initialSessions: const [
        BillSession(
          id: 's-1',
          title: 'Sesi Terproteksi',
          hostName: 'Nadia',
          grandTotalAmount: 50000,
          participantCount: 1,
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('expired-dashboard-app'),
        overrides: [
          authRepositoryProvider.overrideWithValue(expiredAuthRepo),
          billSessionRepositoryProvider.overrideWithValue(sessionRepo),
          profileRepositoryProvider
              .overrideWithValue(InMemoryProfileRepository()),
        ],
        child: const ChiScanApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Token kedaluwarsa — aksi terkunci'), findsOneWidget);

    await tester.tap(find.byKey(const Key('delete-session-s-1')));
    await tester.pumpAndSettle();
    expect(find.text('Hapus Sesi?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-delete-button')));
    await tester.pumpAndSettle();

    expect(find.textContaining('token sudah kedaluwarsa'), findsOneWidget);
    expect((await sessionRepo.fetchSessions()).length, 1);

    await tester.tap(find.byKey(const Key('dashboard-refresh-token-button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Token API aktif'), findsOneWidget);
  });
}
