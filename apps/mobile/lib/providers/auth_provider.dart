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

  @override
  Future<AuthSession?> build() => _repository.restoreSession();

  Future<bool> login({
    required String email,
    required String password,
  }) async {
    if (_isBusy) return false;
    _isBusy = true;
    try {
      final session = await _repository.login(
        email: email.trim(),
        password: password,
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
  }) async {
    if (_isBusy) return false;
    _isBusy = true;
    try {
      final session = await _repository.register(
        name: name.trim(),
        email: email.trim(),
        password: password,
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

  Future<bool> refreshSession() async {
    final current = state.valueOrNull;
    if (_isBusy || current == null) return false;
    _isBusy = true;
    try {
      final refreshed = await _repository.refreshSession(current);
      state = AsyncData(refreshed);
      unawaited(AppLogger.info('Session token refreshed for ${current.user.id}'));
      return true;
    } catch (error) {
      unawaited(AppLogger.warning('Token refresh failed: $error'));
      return false;
    } finally {
      _isBusy = false;
    }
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
