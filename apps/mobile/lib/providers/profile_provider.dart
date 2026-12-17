import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/api_config.dart';
import '../models/user_profile.dart';
import '../repositories/profile_repository.dart';
import '../services/bill_session_api_client.dart';
import 'auth_provider.dart';

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) {
    final session = ref.watch(authProvider).valueOrNull;
    if (ApiConfig.useApi) {
      return ApiProfileRepository(
        tokenProvider: () => ref.read(authProvider).valueOrNull?.accessToken,
        requireValidToken: true,
        isTokenExpired: () =>
            ref.read(authProvider).valueOrNull?.isExpired ?? true,
      );
    }
    final user = session?.user;
    final defaultProfile = user == null
        ? UserProfile.defaultProfile
        : UserProfile(
            id: user.id,
            name: user.name,
            email: user.email,
            phoneNumber: user.id == UserProfile.defaultUserId
                ? UserProfile.defaultProfile.phoneNumber
                : '',
            bankName: user.id == UserProfile.defaultUserId
                ? UserProfile.defaultProfile.bankName
                : 'BCA',
            accountNumber: user.id == UserProfile.defaultUserId
                ? UserProfile.defaultProfile.accountNumber
                : '',
          );
    return LocalProfileRepository.forUser(
      userId: user?.id ?? UserProfile.defaultUserId,
      defaultProfile: defaultProfile,
    );
  },
);

final profileProvider = AsyncNotifierProvider<ProfileNotifier, UserProfile>(
  ProfileNotifier.new,
);

class ProfileNotifier extends AsyncNotifier<UserProfile> {
  ProfileRepository get _repository => ref.read(profileRepositoryProvider);

  @override
  Future<UserProfile> build() => _repository.fetchProfile();

  Future<bool> updateProfile({
    required String name,
    required String email,
    required String phoneNumber,
    required String bankName,
    required String accountNumber,
  }) async {
    final current = state.valueOrNull ?? UserProfile.defaultProfile;
    final updated = current.copyWith(
      name: name.trim(),
      email: email.trim(),
      phoneNumber: phoneNumber.trim(),
      bankName: bankName.trim(),
      accountNumber: accountNumber.trim(),
    );

    state = const AsyncLoading();
    try {
      ref.read(authProvider.notifier).ensureValidSessionForAction();
      final saved = await _repository.updateProfile(updated);
      state = AsyncData(saved);
      return true;
    } catch (error, stackTrace) {
      if (error is ApiException && error.isUnauthorized) {
        await ref.read(authProvider.notifier).handleUnauthorized();
      }
      state = AsyncError(error, stackTrace);
      return false;
    }
  }

  Future<void> retry() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_repository.fetchProfile);
  }
}
