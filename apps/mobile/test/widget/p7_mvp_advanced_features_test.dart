import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chiscan_mobile/models/bill_session.dart';
import 'package:chiscan_mobile/models/user_profile.dart';
import 'package:chiscan_mobile/providers/advanced_features_provider.dart';
import 'package:chiscan_mobile/providers/bill_session_provider.dart';
import 'package:chiscan_mobile/providers/profile_provider.dart';
import 'package:chiscan_mobile/repositories/bill_session_repository.dart';
import 'package:chiscan_mobile/repositories/profile_repository.dart';
import 'package:chiscan_mobile/screens/create_session_screen.dart';
import 'package:chiscan_mobile/screens/dashboard_screen.dart';
import 'package:chiscan_mobile/screens/session_detail_screen.dart';
import 'package:chiscan_mobile/services/notification_service.dart';

void main() {
  Widget buildTestScope({
    required Widget child,
    BillSessionRepository? repository,
    ProfileRepository? profileRepository,
    NotificationService? notificationService,
  }) {
    return ProviderScope(
      overrides: [
        if (repository != null)
          billSessionRepositoryProvider.overrideWithValue(repository),
        if (profileRepository != null)
          profileRepositoryProvider.overrideWithValue(profileRepository),
        if (notificationService != null)
          notificationServiceProvider.overrideWithValue(notificationService),
      ],
      child: MaterialApp(home: child),
    );
  }

  group('P7 Form Sesi & Kalkulasi Langsung', () {
    testWidgets('1. Form menampilkan ringkasan perhitungan langsung',
        (tester) async {
      await tester.pumpWidget(
        buildTestScope(
          child: const CreateSessionScreen(),
          profileRepository: InMemoryProfileRepository(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Info Sesi & Pembayar Utama'), findsOneWidget);
      expect(find.byKey(const Key('quick-total-field')), findsOneWidget);
      expect(find.byKey(const Key('scan-receipt-button')), findsNothing);
      expect(find.byKey(const Key('detect-location-button')), findsNothing);
    });

    testWidgets('2. Chip gunakan nama profil mengisi nama host',
        (tester) async {
      await tester.pumpWidget(
        buildTestScope(
          child: const CreateSessionScreen(),
          profileRepository: InMemoryProfileRepository(
            initialProfile: UserProfile.defaultProfile.copyWith(name: 'Nadia'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('use-profile-host-chip')));
      await tester.pumpAndSettle();
      final hostField = tester.widget<TextFormField>(
        find.byKey(const Key('host-name-field')),
      );
      expect(hostField.controller?.text, 'Nadia');
    });
  });

  group('P7 Advanced Features - Notifikasi (Bill Reminder & Settlement)', () {
    testWidgets(
        '5. Notifikasi Sukses - mengirim pengingat tagihan dari dashboard',
        (tester) async {
      final notificationService = NotificationService(
          initialPermission: NotificationPermissionStatus.granted);
      final repo = InMemoryBillSessionRepository(
        initialSessions: const [
          BillSession(
            id: 'demo-p7',
            title: 'Makan Bareng Tim',
            hostName: 'Nadia',
            grandTotalAmount: 180000,
            participantCount: 3,
          ),
        ],
      );

      await tester.pumpWidget(
        buildTestScope(
          child: const DashboardScreen(),
          repository: repo,
          profileRepository: InMemoryProfileRepository(),
          notificationService: notificationService,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Makan Bareng Tim'), findsOneWidget);
      await tester.tap(find.byKey(const Key('notify-session-demo-p7')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Pengingat "Makan Bareng Tim" disalin'),
          findsOneWidget);
    });

    testWidgets(
        '6. Pengingat dapat disalin tanpa memerlukan izin notifikasi platform',
        (tester) async {
      final notificationService = NotificationService(
          initialPermission: NotificationPermissionStatus.denied);
      final repo = InMemoryBillSessionRepository(
        initialSessions: const [
          BillSession(
            id: 'demo-p7',
            title: 'Makan Bareng Tim',
            hostName: 'Nadia',
            grandTotalAmount: 180000,
            participantCount: 3,
          ),
        ],
      );

      await tester.pumpWidget(
        buildTestScope(
          child: const DashboardScreen(),
          repository: repo,
          profileRepository: InMemoryProfileRepository(),
          notificationService: notificationService,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('notify-session-demo-p7')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Pengingat "Makan Bareng Tim" disalin'),
          findsOneWidget);
    });
  });

  group('P7 MVP Flow - SessionDetailScreen & Pembagian Tagihan', () {
    testWidgets(
        '7. Alur MVP - navigasi detail, kalkulasi per orang, rekening host, dan salin ringkasan',
        (tester) async {
      const session = BillSession(
        id: '1',
        title: 'Makan Siang Sederhana',
        hostName: 'Ahmad',
        grandTotalAmount: 150000,
        participantCount: 3,
        participants: [
          BillParticipant(id: 'p1', name: 'Ahmad'),
          BillParticipant(id: 'p2', name: 'Siti'),
          BillParticipant(id: 'p3', name: 'Budi'),
        ],
      );

      await tester.pumpWidget(
        buildTestScope(
          child: const SessionDetailScreen(session: session),
          profileRepository: InMemoryProfileRepository(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Makan Siang Sederhana'), findsOneWidget);
      expect(
          find.byKey(const Key('session-detail-total-amount')), findsOneWidget);
      expect(find.text('Rp 150.000'), findsOneWidget);
      expect(find.text('Rata-rata: Rp 50.000 / orang'), findsOneWidget);
      expect(find.text('BCA • 8830123456'), findsOneWidget);
      expect(find.text('Bagian: Rp 50.000'), findsNWidgets(3));

      await tester.ensureVisible(find.byKey(const Key('copy-summary-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('copy-summary-button')));
      await tester.pumpAndSettle();

      expect(find.text('Ringkasan tagihan disalin ke clipboard!'),
          findsOneWidget);
    });
  });
}
