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

void main() {
  testWidgets(
      'ChiScanApp smoke test menampilkan judul appBar dan data sesi saat sudah login',
      (WidgetTester tester) async {
    final fakeRepo = InMemoryBillSessionRepository(
      initialSessions: const [
        BillSession(
          id: '1',
          title: 'Sesi Uji',
          hostName: 'Host Uji',
          grandTotalAmount: 10000,
          participantCount: 1,
        ),
      ],
    );
    final fakeAuthRepo = InMemoryAuthRepository(
      initialSession: AuthSession(
        user: AuthUser(
          id: UserProfile.defaultUserId,
          name: UserProfile.defaultProfile.name,
          email: UserProfile.defaultProfile.email,
        ),
        accessToken: 'smoke.access.token',
        refreshToken: 'smoke-refresh-token',
        expiresAt: DateTime.now().add(const Duration(hours: 2)),
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(fakeAuthRepo),
          billSessionRepositoryProvider.overrideWithValue(fakeRepo),
          profileRepositoryProvider
              .overrideWithValue(InMemoryProfileRepository()),
        ],
        child: const ChiScanApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sesi Tagihan'), findsOneWidget);
    expect(find.text('Sesi Uji'), findsOneWidget);
  });
}
