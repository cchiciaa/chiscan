import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/api_config.dart';
import '../models/bill_session.dart';
import '../models/user_profile.dart';
import '../repositories/bill_session_repository.dart';
import '../services/bill_session_api_client.dart';
import 'auth_provider.dart';

final billSessionApiClientProvider = Provider<BillSessionApiClient>(
  (ref) => BillSessionApiClient(
    tokenProvider: () => ref.read(authProvider).valueOrNull?.accessToken,
    requireValidToken: ApiConfig.useApi,
    isTokenExpired: () => ref.read(authProvider).valueOrNull?.isExpired ?? true,
  ),
);

final billSessionRepositoryProvider = Provider<BillSessionRepository>(
  (ref) {
    final userId = ref.watch(authProvider).valueOrNull?.user.id ??
        UserProfile.defaultUserId;
    return ApiConfig.useApi
        ? ApiBillSessionRepository(
            apiClient: ref.watch(billSessionApiClientProvider))
        : LocalBillSessionRepository.forUser(userId: userId);
  },
);

final billSessionsProvider =
    AsyncNotifierProvider<BillSessionsNotifier, List<BillSession>>(
  BillSessionsNotifier.new,
);

class BillSessionsNotifier extends AsyncNotifier<List<BillSession>> {
  BillSessionRepository get _repository =>
      ref.read(billSessionRepositoryProvider);

  @override
  Future<List<BillSession>> build() => _repository.fetchSessions();

  Future<void> retry() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_repository.fetchSessions);
  }

  Future<bool> deleteSession(String id) async {
    state = const AsyncLoading();
    try {
      ref.read(authProvider.notifier).ensureValidSessionForAction();
      await _repository.deleteSession(id);
      state = await AsyncValue.guard(_repository.fetchSessions);
      return true;
    } catch (error, stackTrace) {
      if (error is ApiException && error.isUnauthorized) {
        await ref.read(authProvider.notifier).handleUnauthorized();
      }
      state = AsyncError(error, stackTrace);
      return false;
    }
  }
}

final createSessionProvider =
    AsyncNotifierProvider<CreateSessionNotifier, void>(
  CreateSessionNotifier.new,
);

class CreateSessionNotifier extends AsyncNotifier<void> {
  BillSessionRepository get _repository =>
      ref.read(billSessionRepositoryProvider);

  @override
  FutureOr<void> build() {}

  Future<bool> submit({
    required String title,
    required String hostName,
    String? id,
    List<BillParticipant>? participants,
    List<BillItem>? items,
    int taxBasisPoints = 0,
    int serviceBasisPoints = 0,
    int discountAmount = 0,
    int? grandTotalAmount,
  }) async {
    if (state.isLoading) return false;
    state = const AsyncLoading();
    try {
      ref.read(authProvider.notifier).ensureValidSessionForAction();
      if (id != null) {
        await _repository.updateSession(
          id: id,
          title: title.trim(),
          hostName: hostName.trim(),
          participants: participants,
          items: items,
          taxBasisPoints: taxBasisPoints,
          serviceBasisPoints: serviceBasisPoints,
          discountAmount: discountAmount,
          grandTotalAmount: grandTotalAmount,
        );
      } else {
        await _repository.createSession(
          title: title.trim(),
          hostName: hostName.trim(),
          participants: participants,
          items: items,
          taxBasisPoints: taxBasisPoints,
          serviceBasisPoints: serviceBasisPoints,
          discountAmount: discountAmount,
          grandTotalAmount: grandTotalAmount,
        );
      }
      ref.invalidate(billSessionsProvider);
      state = const AsyncData(null);
      return true;
    } catch (error, stackTrace) {
      if (error is ApiException && error.isUnauthorized) {
        await ref.read(authProvider.notifier).handleUnauthorized();
      }
      state = AsyncError(error, stackTrace);
      return false;
    }
  }
}
