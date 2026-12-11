import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chiscan_mobile/config/api_config.dart';
import 'package:chiscan_mobile/providers/auth_provider.dart';
import 'package:chiscan_mobile/providers/bill_session_provider.dart';
import 'package:chiscan_mobile/providers/profile_provider.dart';
import 'package:chiscan_mobile/repositories/auth_repository.dart';
import 'package:chiscan_mobile/repositories/bill_session_repository.dart';
import 'package:chiscan_mobile/repositories/profile_repository.dart';

void main() {
  test('repository providers select local storage unless API_BASE_URL is set',
      () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(
      container.read(authRepositoryProvider),
      ApiConfig.useApi
          ? isA<ApiAuthRepository>()
          : isA<LocalAuthRepository>(),
    );
    expect(
      container.read(billSessionRepositoryProvider),
      ApiConfig.useApi
          ? isA<ApiBillSessionRepository>()
          : isA<LocalBillSessionRepository>(),
    );
    expect(
      container.read(profileRepositoryProvider),
      ApiConfig.useApi
          ? isA<ApiProfileRepository>()
          : isA<LocalProfileRepository>(),
    );
  });
}
