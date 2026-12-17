import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/auth_models.dart';
import '../models/user_profile.dart';
import '../services/auth_api_client.dart';
import '../services/token_service.dart';

abstract interface class AuthRepository {
  Future<AuthSession?> restoreSession();
  Future<AuthSession> login({
    required String email,
    required String password,
    Duration tokenTtl = const Duration(minutes: 15),
  });
  Future<AuthSession> register({
    required String name,
    required String email,
    required String password,
    Duration tokenTtl = const Duration(minutes: 15),
  });
  Future<AuthSession> loginWithToken({required String accessToken});
  Future<AuthSession> refreshSession(
    AuthSession currentSession, {
    Duration tokenTtl = const Duration(minutes: 15),
  });
  Future<void> logout();
}

class _StoredLocalUser {
  const _StoredLocalUser({
    required this.user,
    required this.salt,
    required this.passwordHash,
  });

  final AuthUser user;
  final String salt;
  final String passwordHash;

  Map<String, dynamic> toJson() => {
        'user': user.toJson(),
        'salt': salt,
        'passwordHash': passwordHash,
      };

  factory _StoredLocalUser.fromJson(Map<String, dynamic> json) {
    final userRaw = json['user'];
    final salt = json['salt'];
    final passwordHash = json['passwordHash'];
    if (userRaw is! Map ||
        salt is! String ||
        salt.isEmpty ||
        passwordHash is! String ||
        passwordHash.isEmpty) {
      throw const FormatException('Data pengguna lokal tidak valid.');
    }
    return _StoredLocalUser(
      user: AuthUser.fromJson(Map<String, dynamic>.from(userRaw)),
      salt: salt,
      passwordHash: passwordHash,
    );
  }
}

class _LoginAttemptState {
  int failedAttempts = 0;
  DateTime? lockedUntil;
}

class LocalAuthRepository implements AuthRepository {
  LocalAuthRepository([
    SharedPreferences? preferences,
    TokenService? tokenService,
    DateTime Function()? clock,
  ])  : _preferences = preferences,
        _tokenService = tokenService ?? TokenService(),
        _clock = clock ?? DateTime.now;

  static const String usersStorageKey = 'chiscan_auth_users_v1';
  static const String sessionStorageKey = 'chiscan_auth_session_v1';
  static const int maxFailedAttempts = 5;
  static const Duration lockoutDuration = Duration(seconds: 30);

  SharedPreferences? _preferences;
  final TokenService _tokenService;
  final DateTime Function() _clock;
  final Map<String, _LoginAttemptState> _attemptStates = {};

  DateTime _now() => _clock();

  Future<SharedPreferences> get _storage async =>
      _preferences ??= await SharedPreferences.getInstance();

  Future<List<_StoredLocalUser>> _loadUsers(SharedPreferences prefs) async {
    final raw = prefs.getString(usersStorageKey);
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw) as List<dynamic>;
        return decoded
            .whereType<Map>()
            .map((item) =>
                _StoredLocalUser.fromJson(Map<String, dynamic>.from(item)))
            .toList();
      } catch (_) {}
    }

    final salt = _tokenService.generateSalt();
    final seeded = [
      _StoredLocalUser(
        user: AuthUser(
          id: UserProfile.defaultUserId,
          name: UserProfile.defaultProfile.name,
          email: UserProfile.defaultProfile.email,
        ),
        salt: salt,
        passwordHash: _tokenService.hashPassword('ChiScan123', salt),
      ),
    ];
    await _saveUsers(prefs, seeded);
    return seeded;
  }

  Future<void> _saveUsers(
    SharedPreferences prefs,
    List<_StoredLocalUser> users,
  ) async {
    await prefs.setString(
      usersStorageKey,
      jsonEncode(users.map((entry) => entry.toJson()).toList()),
    );
  }

  Future<void> _saveSession(
    SharedPreferences prefs,
    AuthSession session,
  ) async {
    await prefs.setString(sessionStorageKey, jsonEncode(session.toJson()));
  }

  AuthSession _issueSessionFor(
    AuthUser user, {
    Duration ttl = const Duration(minutes: 15),
  }) {
    final now = _now();
    final accessToken = _tokenService.issueAccessToken(
      user: user,
      issuedAt: now,
      ttl: ttl,
    );
    final refreshToken = _tokenService.generateRefreshToken();
    return AuthSession(
      user: user,
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAt: now.add(ttl),
    );
  }

  @override
  Future<AuthSession?> restoreSession() async {
    try {
      final prefs = await _storage;
      final raw = prefs.getString(sessionStorageKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        await prefs.remove(sessionStorageKey);
        return null;
      }
      final session = AuthSession.fromJson(decoded);
      final now = _now();
      final tokenValid =
          _tokenService.verifyAccessToken(session.accessToken, now: now);
      if (!tokenValid || session.isExpiredAt(now)) {
        await prefs.remove(sessionStorageKey);
        return null;
      }
      return session;
    } catch (_) {
      try {
        final prefs = await _storage;
        await prefs.remove(sessionStorageKey);
      } catch (_) {}
      return null;
    }
  }

  @override
  Future<AuthSession> login({
    required String email,
    required String password,
    Duration tokenTtl = const Duration(minutes: 15),
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final now = _now();
    final attempt = _attemptStates.putIfAbsent(
      normalizedEmail,
      _LoginAttemptState.new,
    );

    if (attempt.lockedUntil != null && now.isBefore(attempt.lockedUntil!)) {
      final remainingSeconds =
          attempt.lockedUntil!.difference(now).inSeconds.clamp(1, 60);
      throw AuthException(
        'Terlalu banyak percobaan gagal. Coba lagi dalam $remainingSeconds detik.',
        code: 'rate_limited',
      );
    }

    final prefs = await _storage;
    final users = await _loadUsers(prefs);
    final matched = users.where(
      (entry) => entry.user.email.toLowerCase() == normalizedEmail,
    );

    final validCredentials = matched.isNotEmpty &&
        _tokenService.verifyPassword(
          password,
          matched.first.salt,
          matched.first.passwordHash,
        );

    if (!validCredentials) {
      attempt.failedAttempts++;
      if (attempt.failedAttempts >= maxFailedAttempts) {
        attempt.lockedUntil = now.add(lockoutDuration);
        throw const AuthException(
          'Terlalu banyak percobaan gagal. Akun dikunci sementara selama 30 detik.',
          code: 'rate_limited',
        );
      }
      throw const AuthException(
        'Email atau kata sandi salah.',
        code: 'invalid_credentials',
      );
    }

    _attemptStates.remove(normalizedEmail);
    final session = _issueSessionFor(matched.first.user, ttl: tokenTtl);
    await _saveSession(prefs, session);
    return session;
  }

  @override
  Future<AuthSession> register({
    required String name,
    required String email,
    required String password,
    Duration tokenTtl = const Duration(minutes: 15),
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final trimmedName = name.trim();
    final prefs = await _storage;
    final users = await _loadUsers(prefs);

    final exists = users.any(
      (entry) => entry.user.email.toLowerCase() == normalizedEmail,
    );
    if (exists) {
      throw const AuthException(
        'Email sudah terdaftar. Silakan masuk atau gunakan email lain.',
        code: 'email_exists',
      );
    }

    final salt = _tokenService.generateSalt();
    final newUser = AuthUser(
      id: 'user-${_now().microsecondsSinceEpoch}',
      name: trimmedName,
      email: normalizedEmail,
    );
    users.add(
      _StoredLocalUser(
        user: newUser,
        salt: salt,
        passwordHash: _tokenService.hashPassword(password, salt),
      ),
    );
    await _saveUsers(prefs, users);

    final session = _issueSessionFor(newUser, ttl: tokenTtl);
    await _saveSession(prefs, session);
    return session;
  }

  @override
  Future<AuthSession> loginWithToken({required String accessToken}) async {
    final trimmed = accessToken.trim();
    final verified = _tokenService.verifyAndDecodeAccessToken(
      trimmed,
      now: _now(),
    );
    if (verified == null) {
      throw const AuthException(
        'Token tidak valid, rusak, atau sudah kedaluwarsa.',
        code: 'invalid_token',
      );
    }
    final prefs = await _storage;
    final session = AuthSession(
      user: verified.user,
      accessToken: trimmed,
      refreshToken: _tokenService.generateRefreshToken(),
      expiresAt: verified.expiresAt,
    );
    await _saveSession(prefs, session);
    return session;
  }

  @override
  Future<AuthSession> refreshSession(
    AuthSession currentSession, {
    Duration tokenTtl = const Duration(minutes: 15),
  }) async {
    final prefs = await _storage;
    final users = await _loadUsers(prefs);
    final exists =
        users.any((entry) => entry.user.id == currentSession.user.id);
    if (!exists) {
      throw const AuthException(
        'Sesi akun tidak ditemukan. Silakan masuk kembali.',
        code: 'unauthorized',
      );
    }
    final refreshed = _issueSessionFor(currentSession.user, ttl: tokenTtl);
    await _saveSession(prefs, refreshed);
    return refreshed;
  }

  @override
  Future<void> logout() async {
    try {
      final prefs = await _storage;
      await prefs.remove(sessionStorageKey);
    } catch (_) {}
  }
}

class ApiAuthRepository implements AuthRepository {
  ApiAuthRepository({
    AuthApiClient? apiClient,
    SharedPreferences? preferences,
    DateTime Function()? clock,
  })  : _apiClient = apiClient ?? AuthApiClient(),
        _preferences = preferences,
        _clock = clock ?? DateTime.now;

  static const String sessionStorageKey = 'chiscan_api_auth_session_v1';

  final AuthApiClient _apiClient;
  SharedPreferences? _preferences;
  final DateTime Function() _clock;

  Future<SharedPreferences> get _storage async =>
      _preferences ??= await SharedPreferences.getInstance();

  Future<void> _persistSession(AuthSession session) async {
    try {
      final prefs = await _storage;
      await prefs.setString(sessionStorageKey, jsonEncode(session.toJson()));
    } catch (_) {}
  }

  @override
  Future<AuthSession?> restoreSession() async {
    try {
      final prefs = await _storage;
      final raw = prefs.getString(sessionStorageKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        await prefs.remove(sessionStorageKey);
        return null;
      }
      final session = AuthSession.fromJson(decoded);
      if (session.isExpiredAt(_clock())) {
        await prefs.remove(sessionStorageKey);
        return null;
      }
      return session;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<AuthSession> login({
    required String email,
    required String password,
    Duration tokenTtl = const Duration(minutes: 15),
  }) async {
    final session = await _apiClient.login(email: email, password: password);
    await _persistSession(session);
    return session;
  }

  @override
  Future<AuthSession> register({
    required String name,
    required String email,
    required String password,
    Duration tokenTtl = const Duration(minutes: 15),
  }) async {
    final session = await _apiClient.register(
      name: name,
      email: email,
      password: password,
    );
    await _persistSession(session);
    return session;
  }

  @override
  Future<AuthSession> loginWithToken({required String accessToken}) async {
    final session = await _apiClient.verifyToken(accessToken: accessToken);
    await _persistSession(session);
    return session;
  }

  @override
  Future<AuthSession> refreshSession(
    AuthSession currentSession, {
    Duration tokenTtl = const Duration(minutes: 15),
  }) async {
    final refreshed = await _apiClient.refreshToken(
      refreshToken: currentSession.refreshToken,
    );
    await _persistSession(refreshed);
    return refreshed;
  }

  @override
  Future<void> logout() async {
    try {
      final session = await restoreSession();
      if (session != null) {
        await _apiClient.logout(accessToken: session.accessToken);
      }
    } catch (_) {
    } finally {
      try {
        final prefs = await _storage;
        await prefs.remove(sessionStorageKey);
      } catch (_) {}
    }
  }
}

class InMemoryAuthRepository implements AuthRepository {
  InMemoryAuthRepository({
    AuthSession? initialSession,
    this.failure,
    this.submitCompleter,
    TokenService? tokenService,
  })  : _currentSession = initialSession,
        _tokenService = tokenService ?? TokenService() {
    _passwords['nadia@chiscan.app'] = 'ChiScan123';
    _users['nadia@chiscan.app'] = AuthUser(
      id: UserProfile.defaultUserId,
      name: UserProfile.defaultProfile.name,
      email: UserProfile.defaultProfile.email,
    );
    if (initialSession != null) {
      _users[initialSession.user.email.toLowerCase()] = initialSession.user;
    }
  }

  AuthSession? _currentSession;
  Object? failure;
  Completer<AuthSession>? submitCompleter;
  final TokenService _tokenService;
  final Map<String, AuthUser> _users = {};
  final Map<String, String> _passwords = {};

  int loginCount = 0;
  int registerCount = 0;
  int logoutCount = 0;

  AuthSession _issue(
    AuthUser user, {
    Duration ttl = const Duration(minutes: 15),
  }) {
    final now = DateTime.now();
    return AuthSession(
      user: user,
      accessToken: _tokenService.issueAccessToken(
        user: user,
        issuedAt: now,
        ttl: ttl,
      ),
      refreshToken: _tokenService.generateRefreshToken(),
      expiresAt: now.add(ttl),
    );
  }

  @override
  Future<AuthSession?> restoreSession() async => _currentSession;

  @override
  Future<AuthSession> login({
    required String email,
    required String password,
    Duration tokenTtl = const Duration(minutes: 15),
  }) async {
    loginCount++;
    if (submitCompleter != null) return submitCompleter!.future;
    if (failure != null) throw failure!;
    final normalized = email.trim().toLowerCase();
    final user = _users[normalized];
    if (user == null || _passwords[normalized] != password) {
      throw const AuthException(
        'Email atau kata sandi salah.',
        code: 'invalid_credentials',
      );
    }
    _currentSession = _issue(user, ttl: tokenTtl);
    return _currentSession!;
  }

  @override
  Future<AuthSession> loginWithToken({required String accessToken}) async {
    loginCount++;
    if (submitCompleter != null) return submitCompleter!.future;
    if (failure != null) throw failure!;
    final trimmed = accessToken.trim();
    final verified = _tokenService.verifyAndDecodeAccessToken(trimmed);
    if (verified == null) {
      throw const AuthException(
        'Token tidak valid, rusak, atau sudah kedaluwarsa.',
        code: 'invalid_token',
      );
    }
    _users.putIfAbsent(verified.user.email.toLowerCase(), () => verified.user);
    _currentSession = AuthSession(
      user: verified.user,
      accessToken: trimmed,
      refreshToken: _tokenService.generateRefreshToken(),
      expiresAt: verified.expiresAt,
    );
    return _currentSession!;
  }

  @override
  Future<AuthSession> register({
    required String name,
    required String email,
    required String password,
    Duration tokenTtl = const Duration(minutes: 15),
  }) async {
    registerCount++;
    if (submitCompleter != null) return submitCompleter!.future;
    if (failure != null) throw failure!;
    final normalized = email.trim().toLowerCase();
    if (_users.containsKey(normalized)) {
      throw const AuthException(
        'Email sudah terdaftar. Silakan masuk atau gunakan email lain.',
        code: 'email_exists',
      );
    }
    final user = AuthUser(
      id: 'user-${_users.length + 1}',
      name: name.trim(),
      email: normalized,
    );
    _users[normalized] = user;
    _passwords[normalized] = password;
    _currentSession = _issue(user, ttl: tokenTtl);
    return _currentSession!;
  }

  @override
  Future<AuthSession> refreshSession(
    AuthSession currentSession, {
    Duration tokenTtl = const Duration(minutes: 15),
  }) async {
    if (failure != null) throw failure!;
    _currentSession = _issue(currentSession.user, ttl: tokenTtl);
    return _currentSession!;
  }

  @override
  Future<void> logout() async {
    logoutCount++;
    _currentSession = null;
  }
}
