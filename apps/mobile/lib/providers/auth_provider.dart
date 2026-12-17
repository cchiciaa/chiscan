import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/api_config.dart';
import '../models/auth_models.dart';
import '../repositories/auth_repository.dart';
import '../services/app_logger.dart';
import '../services/auth_api_client.dart';
import 'bill_session_provider.dart';
import 'profile_provider.dart';

final authApiClientProvider = Provider<AuthApiClient>(
  (ref) => AuthApiClient(),
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => ApiConfig.useApi
      ? ApiAuthRepository(apiClient: ref.watch(authApiClientProvider))
      : LocalAuthRepository(),
);

final authProvider = AsyncNotifierProvider<AuthNotifier, AuthSession?>(
  AuthNotifier.new,
);

class AuthNotifier extends AsyncNotifier<AuthSession?> {
  AuthRepository get _repository => ref.read(authRepositoryProvider);
  bool _isBusy = false;
  Duration _activeTokenTtl = const Duration(minutes: 15);

  @override
  Future<AuthSession?> build() => _repository.restoreSession();

  String? ensureValidSessionForAction({DateTime? now}) {
    final session = state.valueOrNull;
    if (session == null) return null;
    final currentNow = now ?? DateTime.now();
    if (session.isExpiredAt(currentNow)) {
      unawaited(
        AppLogger.warning(
          'Blocked action due to expired token for ${session.user.id}',
        ),
      );
      throw const AuthException(
        'Akses ditolak: token sudah kedaluwarsa. Perbarui token atau masuk kembali.',
        code: 'token_expired',
      );
    }
    return session.accessToken;
  }

  Future<bool> login({
    required String email,
    required String password,
    Duration tokenTtl = const Duration(minutes: 15),
  }) async {
    if (_isBusy) return false;
    _isBusy = true;
    try {
      _activeTokenTtl = tokenTtl;
      final session = await _repository.login(
        email: email.trim(),
        password: password,
        tokenTtl: tokenTtl,
      );
      state = AsyncData(session);
      _invalidateUserScopedProviders();
      unawaited(AppLogger.info('User login succeeded for ${session.user.id}'));
      return true;
    } catch (error) {
      unawaited(AppLogger.warning('User login failed: $error'));
      rethrow;
    } finally {
      _isBusy = false;
    }
  }

  Future<bool> register({
    required String name,
    required String email,
    required String password,
    Duration tokenTtl = const Duration(minutes: 15),
  }) async {
    if (_isBusy) return false;
    _isBusy = true;
    try {
      _activeTokenTtl = tokenTtl;
      final session = await _repository.register(
        name: name.trim(),
        email: email.trim(),
        password: password,
        tokenTtl: tokenTtl,
      );
      state = AsyncData(session);
      _invalidateUserScopedProviders();
      unawaited(
          AppLogger.info('User registration succeeded for ${session.user.id}'));
      return true;
    } catch (error) {
      unawaited(AppLogger.warning('User registration failed: $error'));
      rethrow;
    } finally {
      _isBusy = false;
    }
  }

  Future<bool> loginWithToken({required String accessToken}) async {
    if (_isBusy) return false;
    _isBusy = true;
    try {
      final session = await _repository.loginWithToken(
        accessToken: accessToken.trim(),
      );
      state = AsyncData(session);
      _invalidateUserScopedProviders();
      unawaited(
          AppLogger.info('User token login succeeded for ${session.user.id}'));
      return true;
    } catch (error) {
      unawaited(AppLogger.warning('User token login failed: $error'));
      rethrow;
    } finally {
      _isBusy = false;
    }
  }

  Future<bool> refreshSession({Duration? tokenTtl}) async {
    final current = state.valueOrNull;
    if (_isBusy || current == null) return false;
    _isBusy = true;
    try {
      final effectiveTtl = tokenTtl ?? _activeTokenTtl;
      final refreshed = await _repository.refreshSession(
        current,
        tokenTtl: effectiveTtl,
      );
      state = AsyncData(refreshed);
      unawaited(
          AppLogger.info('Session token refreshed for ${current.user.id}'));
      return true;
    } catch (error) {
      unawaited(AppLogger.warning('Token refresh failed: $error'));
      return false;
    } finally {
      _isBusy = false;
    }
  }

  Future<void> handleUnauthorized() async {
    final currentUserId = state.valueOrNull?.user.id;
    await _repository.logout();
    state = const AsyncData(null);
    _invalidateUserScopedProviders();
    unawaited(
      AppLogger.warning('Session cleared after unauthorized API response for $currentUserId'),
    );
  }

  Future<void> logout() async {
    if (_isBusy) return;
    _isBusy = true;
    try {
      final currentUserId = state.valueOrNull?.user.id;
      await _repository.logout();
      state = const AsyncData(null);
      _invalidateUserScopedProviders();
      unawaited(AppLogger.info('User logout completed for $currentUserId'));
    } finally {
      _isBusy = false;
    }
  }

  void _invalidateUserScopedProviders() {
    ref.invalidate(billSessionsProvider);
    ref.invalidate(profileProvider);
  }
}
