import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chiscan_mobile/models/bill_session.dart';
import 'package:chiscan_mobile/providers/profile_provider.dart';
import 'package:chiscan_mobile/repositories/profile_repository.dart';
import 'package:chiscan_mobile/screens/create_session_screen.dart';
import 'package:chiscan_mobile/screens/session_detail_screen.dart';

void main() {
  Widget buildTestApp({required Widget child}) {
    return ProviderScope(
      overrides: [
        profileRepositoryProvider.overrideWithValue(InMemoryProfileRepository()),
      ],
      child: MaterialApp(home: child),
    );
  }

  group('01 & 02. Layout Adaptif & Keyboard-safe UI', () {
    testWidgets(
        '01. Layout adaptif - berjalan mulus pada layar kecil (320px) dan layar lebar (1024px)',
        (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestApp(child: const CreateSessionScreen()));
      await tester.pumpAndSettle();

      expect(find.byType(CreateSessionScreen), findsOneWidget);
      expect(tester.takeException(), isNull);

      tester.view.physicalSize = const Size(1024, 768);
      await tester.pumpWidget(buildTestApp(child: const CreateSessionScreen()));
      await tester.pumpAndSettle();

      expect(find.byType(CreateSessionScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        '02. Keyboard-safe UI - form dapat di-scroll dan menyembunyikan keyboard saat di-drag',
        (tester) async {
      await tester.pumpWidget(buildTestApp(child: const CreateSessionScreen()));
      await tester.pumpAndSettle();

      final listViewFinder = find.byType(ListView);
      expect(listViewFinder, findsOneWidget);

      final listView = tester.widget<ListView>(listViewFinder);
      expect(listView.keyboardDismissBehavior,
          ScrollViewKeyboardDismissBehavior.onDrag);

      final titleFieldFinder = find.byKey(const Key('session-title-field'));
      final titleField = tester.widget<TextField>(find.descendant(
          of: titleFieldFinder, matching: find.byType(TextField)));
      expect(titleField.scrollPadding.bottom, greaterThanOrEqualTo(100));

      final hostFieldFinder = find.byKey(const Key('host-name-field'));
      final hostField = tester.widget<TextField>(find.descendant(
          of: hostFieldFinder, matching: find.byType(TextField)));
      expect(hostField.scrollPadding.bottom, greaterThanOrEqualTo(100));
    });
  });

  group('03. Accessibility Dasar (A11y)', () {
    testWidgets(
        '03. Aksesibilitas - elemen memiliki Semantics label dan teks bantu yang jelas',
        (tester) async {
      await tester.pumpWidget(buildTestApp(child: const CreateSessionScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Nama tempat atau event'), findsOneWidget);
      expect(find.text('Nama host'), findsOneWidget);
      expect(find.text('Wajib diisi sebagai judul sesi tagihan'), findsOneWidget);
      expect(find.text('Ringkasan Perhitungan'), findsOneWidget);
    });
  });

  group('04. Feedback Aksi (Responsivitas Visual Pengguna)', () {
    testWidgets('04. Feedback aksi - menambahkan item manual', (tester) async {
      await tester.pumpWidget(
        buildTestApp(
          child: const CreateSessionScreen(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('item-name-field')));
      await tester.enterText(
          find.byKey(const Key('item-name-field')), 'Nasi Goreng');
      await tester.enterText(
          find.byKey(const Key('item-price-field')), '25000');
      await tester.enterText(find.byKey(const Key('item-quantity-field')), '2');
      await tester.ensureVisible(find.byKey(const Key('add-item-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-item-button')));
      await tester.pumpAndSettle();
      expect(find.text('Nasi Goreng'), findsOneWidget);
      await tester.ensureVisible(find.text('Subtotal: Rp 50.000'));
      await tester.pumpAndSettle();
      expect(find.text('Subtotal: Rp 50.000'), findsOneWidget);
    });

    testWidgets(
        '04. Feedback aksi - salin ringkasan memberikan SnackBar feedback visual seketika',
        (tester) async {
      const session = BillSession(
        id: '1',
        title: 'Makan Bersama',
        hostName: 'Siti',
        grandTotalAmount: 120000,
        participantCount: 2,
      );

      await tester.pumpWidget(
          buildTestApp(child: const SessionDetailScreen(session: session)));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('copy-summary-button')));
      await tester.pumpAndSettle();

      expect(find.text('Ringkasan tagihan disalin ke clipboard!'),
          findsOneWidget);
    });
  });
}
