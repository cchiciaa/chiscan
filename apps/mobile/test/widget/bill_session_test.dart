import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:chiscan_mobile/models/bill_session.dart';
import 'package:chiscan_mobile/providers/bill_session_provider.dart';
import 'package:chiscan_mobile/providers/profile_provider.dart';
import 'package:chiscan_mobile/repositories/bill_session_repository.dart';
import 'package:chiscan_mobile/repositories/profile_repository.dart';
import 'package:chiscan_mobile/screens/create_session_screen.dart';
import 'package:chiscan_mobile/screens/dashboard_screen.dart';
import 'package:chiscan_mobile/screens/session_detail_screen.dart';

class FakeBillSessionRepository implements BillSessionRepository {
  FakeBillSessionRepository({
    this.sessions = const [],
    this.failure,
    this.fetchCompleter,
    this.submitCompleter,
  });

  List<BillSession> sessions;
  Object? failure;
  Completer<List<BillSession>>? fetchCompleter;
  Completer<BillSession>? submitCompleter;
  int createCount = 0;
  int updateCount = 0;
  int deleteCount = 0;

  @override
  Future<List<BillSession>> fetchSessions() async {
    if (fetchCompleter != null) return fetchCompleter!.future;
    if (failure != null) throw failure!;
    return sessions;
  }

  @override
  Future<BillSession> createSession({
    required String title,
    required String hostName,
    List<BillParticipant>? participants,
    List<BillItem>? items,
    int taxBasisPoints = 0,
    int serviceBasisPoints = 0,
    int discountAmount = 0,
    int? grandTotalAmount,
  }) async {
    createCount++;
    if (submitCompleter != null) return submitCompleter!.future;
    if (failure != null) throw failure!;
    final savedItems = items ?? const [];
    final subtotal =
        savedItems.fold<int>(0, (sum, item) => sum + item.totalPrice);
    final sessionWithFees = BillSession(
      id: 'new-$createCount',
      title: title,
      hostName: hostName,
      grandTotalAmount:
          savedItems.isEmpty && grandTotalAmount != null ? grandTotalAmount : subtotal,
      participantCount: participants?.length ?? 0,
      participants: participants ?? const [],
      items: savedItems,
      taxBasisPoints: taxBasisPoints,
      serviceBasisPoints: serviceBasisPoints,
      discountAmount: discountAmount,
    );
    final session = sessionWithFees.copyWith(
      grandTotalAmount: sessionWithFees.calculatedGrandTotal,
    );
    sessions = [session, ...sessions];
    return session;
  }

  @override
  Future<BillSession> updateSession({
    required String id,
    required String title,
    required String hostName,
    List<BillParticipant>? participants,
    List<BillItem>? items,
    int? taxBasisPoints,
    int? serviceBasisPoints,
    int? discountAmount,
    int? grandTotalAmount,
  }) async {
    updateCount++;
    if (failure != null) throw failure!;
    final index = sessions.indexWhere((s) => s.id == id);
    if (index == -1) throw Exception('Sesi tidak ditemukan.');
    final savedParticipants = participants ?? sessions[index].participants;
    final savedItems = items ?? sessions[index].items;
    final oldSession = sessions[index];
    final updated = oldSession.copyWith(
      title: title,
      hostName: hostName,
      participants: savedParticipants,
      items: savedItems,
      participantCount: savedParticipants.length,
      taxBasisPoints: taxBasisPoints,
      serviceBasisPoints: serviceBasisPoints,
      discountAmount: discountAmount,
      grandTotalAmount: savedItems.isEmpty ? grandTotalAmount : null,
    );
    final calculatedTotal = updated.items.isEmpty
        ? updated.grandTotalAmount
        : updated.subtotalAmount +
            (updated.subtotalAmount * updated.taxBasisPoints ~/ 10000) +
            (updated.subtotalAmount * updated.serviceBasisPoints ~/ 10000) -
            updated.discountAmount;
    final saved = updated.copyWith(grandTotalAmount: calculatedTotal);
    sessions = [...sessions]..[index] = saved;
    return saved;
  }

  @override
  Future<void> deleteSession(String id) async {
    deleteCount++;
    if (failure != null) throw failure!;
    sessions = sessions.where((s) => s.id != id).toList();
  }
}

Widget wrap(Widget child, BillSessionRepository repository) {
  return ProviderScope(
    overrides: [
      billSessionRepositoryProvider.overrideWithValue(repository),
      profileRepositoryProvider.overrideWithValue(InMemoryProfileRepository()),
    ],
    child: MaterialApp(home: child),
  );
}

void main() {
  test('Pembagian item dan pembulatan selalu merekonsiliasi total', () {
    const participants = [
      BillParticipant(id: 'p1', name: 'Ahmad'),
      BillParticipant(id: 'p2', name: 'Siti'),
      BillParticipant(id: 'p3', name: 'Budi'),
    ];
    const session = BillSession(
      id: 'allocation',
      title: 'Makan',
      hostName: 'Ahmad',
      grandTotalAmount: 100,
      participantCount: 3,
      participants: participants,
      items: [
        BillItem(
          id: 'i1',
          name: 'Item bersama',
          price: 100,
          quantity: 1,
        ),
      ],
    );

    final shares = session.calculateShares();
    expect(shares.fold<int>(0, (sum, share) => sum + share.amount), 100);
    expect(shares.map((share) => share.amount).toSet().length, 2);
  });

  test('Alokasi kedaluwarsa membagi total ke peserta tersisa', () {
    const participants = [
      BillParticipant(id: 'p1', name: 'Ahmad'),
      BillParticipant(id: 'p2', name: 'Siti'),
    ];
    const session = BillSession(
      id: 'stale-allocation',
      title: 'Makan',
      hostName: 'Ahmad',
      grandTotalAmount: 100,
      participantCount: 2,
      participants: participants,
      items: [
        BillItem(
          id: 'i1',
          name: 'Item dengan alokasi lama',
          price: 100,
          quantity: 1,
          allocatedParticipantIds: ['removed-participant'],
        ),
      ],
    );

    final shares = session.calculateShares();

    expect(shares.map((share) => share.amount), [50, 50]);
    expect(shares.fold<int>(0, (sum, share) => sum + share.amount), 100);
  });

  test('Bagi rata otomatis saat item kosong memakai grandTotalAmount', () {
    const participants = [
      BillParticipant(id: 'p1', name: 'Ahmad'),
      BillParticipant(id: 'p2', name: 'Siti'),
      BillParticipant(id: 'p3', name: 'Budi'),
    ];
    const session = BillSession(
      id: 'quick-split',
      title: 'Ngopi Cepat',
      hostName: 'Ahmad',
      grandTotalAmount: 100000,
      participantCount: 3,
      participants: participants,
    );

    final shares = session.calculateShares();
    expect(shares.fold<int>(0, (sum, share) => sum + share.amount), 100000);
    expect(shares.first.amount, 33334);
    expect(shares[1].amount, 33333);
    expect(shares[2].amount, 33333);
  });

  testWidgets('menampilkan initial loading', (tester) async {
    final completer = Completer<List<BillSession>>();
    final repository = FakeBillSessionRepository(fetchCompleter: completer);
    await tester.pumpWidget(wrap(const DashboardScreen(), repository));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    completer.complete([]);
    await tester.pumpAndSettle();
  });

  testWidgets('menampilkan data berhasil dimuat', (tester) async {
    final repository = FakeBillSessionRepository(
      sessions: [
        const BillSession(
          id: '1',
          title: 'Makan Siang',
          hostName: 'Dina',
          grandTotalAmount: 120000,
          participantCount: 2,
        ),
      ],
    );
    await tester.pumpWidget(wrap(const DashboardScreen(), repository));
    await tester.pumpAndSettle();
    expect(find.text('Makan Siang'), findsOneWidget);
    expect(find.text('Host: Dina • 2 orang'), findsOneWidget);
  });

  testWidgets('menampilkan empty state', (tester) async {
    await tester
        .pumpWidget(wrap(const DashboardScreen(), FakeBillSessionRepository()));
    await tester.pumpAndSettle();
    expect(find.text('Belum ada sesi tagihan.'), findsOneWidget);
  });

  testWidgets('menampilkan error dan retry berhasil', (tester) async {
    final repository = FakeBillSessionRepository(failure: Exception('offline'));
    await tester.pumpWidget(wrap(const DashboardScreen(), repository));
    await tester.pumpAndSettle();
    expect(find.text('Sesi tagihan gagal dimuat.'), findsOneWidget);
    repository.failure = null;
    repository.sessions = [
      const BillSession(
        id: '2',
        title: 'Kopi',
        hostName: 'Raka',
        grandTotalAmount: 50000,
        participantCount: 1,
      ),
    ];
    await tester.tap(find.text('Coba Lagi'));
    await tester.pumpAndSettle();
    expect(find.text('Kopi'), findsOneWidget);
  });

  testWidgets('menampilkan validasi input form', (tester) async {
    await tester.pumpWidget(
        wrap(const CreateSessionScreen(), FakeBillSessionRepository()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('create-session-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('create-session-button')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('session-title-field')));
    await tester.pumpAndSettle();
    expect(find.text('Nama sesi wajib diisi.'), findsOneWidget);
    expect(find.text('Nama host wajib diisi.'), findsOneWidget);
  });

  testWidgets('form menyimpan pajak, biaya layanan, dan diskon pada total sesi',
      (tester) async {
    final repository = FakeBillSessionRepository();
    await tester.pumpWidget(wrap(const CreateSessionScreen(), repository));
    await tester.enterText(
        find.byKey(const Key('session-title-field')), 'Makan Bersama');
    await tester.enterText(find.byKey(const Key('host-name-field')), 'Sari');
    await tester.ensureVisible(find.byKey(const Key('item-name-field')));
    await tester.enterText(find.byKey(const Key('item-name-field')), 'Makanan');
    await tester.enterText(find.byKey(const Key('item-price-field')), '100000');
    await tester.ensureVisible(find.byKey(const Key('add-item-button')));
    await tester.tap(find.byKey(const Key('add-item-button')));
    await tester.pumpAndSettle();
    await tester
        .ensureVisible(find.byKey(const Key('session-tax-percentage-field')));
    await tester.enterText(
        find.byKey(const Key('session-tax-percentage-field')), '10');
    await tester.ensureVisible(
        find.byKey(const Key('session-service-percentage-field')));
    await tester.enterText(
        find.byKey(const Key('session-service-percentage-field')), '5');
    await tester
        .ensureVisible(find.byKey(const Key('session-discount-amount-field')));
    await tester.enterText(
        find.byKey(const Key('session-discount-amount-field')), '1000');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('create-session-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('create-session-button')));
    await tester.pumpAndSettle();

    final created = repository.sessions.single;
    expect(created.taxBasisPoints, 1000);
    expect(created.serviceBasisPoints, 500);
    expect(created.discountAmount, 1000);
    expect(created.grandTotalAmount, 114000);
  });

  testWidgets('form mendukung alokasi item per peserta dan diskon persen',
      (tester) async {
    final repository = FakeBillSessionRepository();
    await tester.pumpWidget(wrap(const CreateSessionScreen(), repository));
    await tester.enterText(
        find.byKey(const Key('session-title-field')), 'Makan Tim');
    await tester.enterText(find.byKey(const Key('host-name-field')), 'Budi');
    await tester.enterText(
        find.byKey(const Key('session-participants-field')), 'Budi, Siti');
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('item-name-field')));
    await tester.enterText(find.byKey(const Key('item-name-field')), 'Steak');
    await tester.enterText(
        find.byKey(const Key('item-price-field')), '100000');
    await tester.ensureVisible(find.text('Siti').last);
    await tester.tap(find.text('Siti').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('add-item-button')));
    await tester.tap(find.byKey(const Key('add-item-button')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('discount-mode-percentage')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('discount-mode-percentage')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('session-discount-amount-field')));
    await tester.enterText(
        find.byKey(const Key('session-discount-amount-field')), '10');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('create-session-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('create-session-button')));
    await tester.pumpAndSettle();

    final created = repository.sessions.single;
    expect(created.discountAmount, 10000);
    expect(created.grandTotalAmount, 90000);
    expect(created.items.single.allocatedParticipantIds.length, 1);
    final shares = created.calculateShares();
    expect(shares.firstWhere((s) => s.participant.name == 'Budi').amount, 0);
    expect(shares.firstWhere((s) => s.participant.name == 'Siti').amount, 90000);
  });

  testWidgets('dashboard dapat mencari sesi dan menandai semua lunas di detail',
      (tester) async {
    final repository = FakeBillSessionRepository(
      sessions: const [
        BillSession(
          id: '1',
          title: 'Kopi Pagi',
          hostName: 'Dina',
          grandTotalAmount: 60000,
          participantCount: 2,
          participants: [
            BillParticipant(id: 'p1', name: 'Dina'),
            BillParticipant(id: 'p2', name: 'Raka'),
          ],
        ),
        BillSession(
          id: '2',
          title: 'Bakso Siang',
          hostName: 'Budi',
          grandTotalAmount: 40000,
          participantCount: 1,
        ),
      ],
    );
    await tester.pumpWidget(wrap(const DashboardScreen(), repository));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const Key('dashboard-search-field')), 'Kopi');
    await tester.pumpAndSettle();
    expect(find.text('Kopi Pagi'), findsOneWidget);
    expect(find.text('Bakso Siang'), findsNothing);

    await tester.tap(find.text('Kopi Pagi'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mark-all-paid-button')));
    await tester.pumpAndSettle();
    expect(find.text('Lunas: 2 • Belum lunas: 0'), findsOneWidget);
  });

  testWidgets('status pembayaran peserta tersimpan dan memperbarui ringkasan',
      (tester) async {
    const session = BillSession(
      id: 'payment-status',
      title: 'Makan Bersama',
      hostName: 'Sari',
      grandTotalAmount: 100,
      participantCount: 1,
      participants: [
        BillParticipant(id: 'participant-1', name: 'Siti'),
      ],
    );
    final repository = FakeBillSessionRepository(sessions: const [session]);
    await tester.pumpWidget(
      wrap(const SessionDetailScreen(session: session), repository),
    );
    await tester.pumpAndSettle();

    expect(find.text('Lunas: 0 • Belum lunas: 1'), findsOneWidget);
    await tester
        .ensureVisible(find.byKey(const Key('payment-status-participant-1')));
    await tester.tap(find.byKey(const Key('payment-status-participant-1')));
    await tester.pumpAndSettle();

    expect(repository.sessions.single.participants.single.status,
        PaymentStatus.paid);
    expect(find.text('Lunas: 1 • Belum lunas: 0'), findsOneWidget);
    expect(find.text('PAID'), findsOneWidget);

    final savedSession = repository.sessions.single;
    await tester.pumpWidget(
      wrap(SessionDetailScreen(session: savedSession), repository),
    );
    await tester.pumpAndSettle();
    expect(find.text('PAID'), findsOneWidget);

    await tester
        .ensureVisible(find.byKey(const Key('payment-status-participant-1')));
    await tester.tap(find.byKey(const Key('payment-status-participant-1')));
    await tester.pumpAndSettle();
    expect(repository.sessions.single.participants.single.status,
        PaymentStatus.unpaid);
    expect(find.text('UNPAID'), findsOneWidget);
  });

  testWidgets('menampilkan loading submit dan mencegah double tap',
      (tester) async {
    final completer = Completer<BillSession>();
    final repository = FakeBillSessionRepository(submitCompleter: completer);
    await tester.pumpWidget(wrap(const CreateSessionScreen(), repository));
    await tester.enterText(
        find.byKey(const Key('session-title-field')), 'Makan Bersama');
    await tester.enterText(find.byKey(const Key('host-name-field')), 'Sari');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('create-session-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('create-session-button')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('create-session-button')));
    expect(repository.createCount, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    completer.complete(
      const BillSession(
        id: 'new',
        title: 'Makan Bersama',
        hostName: 'Sari',
        grandTotalAmount: 0,
        participantCount: 0,
      ),
    );
    await tester.pumpAndSettle();
  });

  testWidgets('CRUD Update - memperbarui sesi yang sudah ada', (tester) async {
    final repository = FakeBillSessionRepository(
      sessions: [
        const BillSession(
          id: '1',
          title: 'Makan Siang Lama',
          hostName: 'Budi',
          grandTotalAmount: 50000,
          participantCount: 1,
        ),
      ],
    );
    await tester.pumpWidget(wrap(const DashboardScreen(), repository));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('edit-session-1')));
    await tester.pumpAndSettle();

    expect(find.text('Ubah Sesi Tagihan'), findsOneWidget);
    await tester.enterText(
        find.byKey(const Key('session-title-field')), 'Makan Siang Baru');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('create-session-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('create-session-button')));
    await tester.pumpAndSettle();

    expect(repository.updateCount, 1);
    expect(find.text('Makan Siang Baru'), findsOneWidget);
  });

  testWidgets('CRUD Update - ID peserta baru tidak bentrok dengan peserta lama',
      (tester) async {
    final repository = FakeBillSessionRepository(
      sessions: [
        const BillSession(
          id: '1',
          title: 'Makan Siang',
          hostName: 'Budi',
          grandTotalAmount: 50000,
          participantCount: 1,
          participants: [
            BillParticipant(id: 'p-0', name: 'Siti', status: PaymentStatus.paid),
          ],
        ),
      ],
    );
    await tester.pumpWidget(wrap(const DashboardScreen(), repository));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('edit-session-1')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('session-participants-field')),
      'Budi, Siti',
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('create-session-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('create-session-button')));
    await tester.pumpAndSettle();

    final participants = repository.sessions.single.participants;
    expect(participants.map((p) => p.id).toSet().length, 2);
    expect(
      participants.firstWhere((p) => p.name == 'Siti').status,
      PaymentStatus.paid,
    );
  });

  testWidgets('CRUD Delete - menghapus sesi dengan konfirmasi dialog',
      (tester) async {
    final repository = FakeBillSessionRepository(
      sessions: [
        const BillSession(
          id: '1',
          title: 'Sesi Hapus',
          hostName: 'Budi',
          grandTotalAmount: 50000,
          participantCount: 1,
        ),
      ],
    );
    await tester.pumpWidget(wrap(const DashboardScreen(), repository));
    await tester.pumpAndSettle();
    expect(find.text('Sesi Hapus'), findsOneWidget);

    await tester.tap(find.byKey(const Key('delete-session-1')));
    await tester.pumpAndSettle();

    expect(find.text('Hapus Sesi?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-delete-button')));
    await tester.pumpAndSettle();

    expect(repository.deleteCount, 1);
    expect(find.text('Sesi Hapus'), findsNothing);
    expect(find.text('Belum ada sesi tagihan.'), findsOneWidget);
  });

  test(
      'Persistence Test - data tersimpan di SharedPreferences dan bertahan setelah restart',
      () async {
    SharedPreferences.setMockInitialValues({});
    final storage = await SharedPreferences.getInstance();

    final repoFirstRun = LocalBillSessionRepository(storage);
    final initialList = await repoFirstRun.fetchSessions();
    expect(initialList, isEmpty);

    final created = await repoFirstRun.createSession(
      title: 'Nasi Padang Berkah',
      hostName: 'Ahmad',
      participants: const [
        BillParticipant(
          id: 'participant-1',
          name: 'Siti',
          status: PaymentStatus.paid,
        ),
      ],
      items: const [
        BillItem(
          id: 'item-1',
          name: 'Makanan',
          price: 100000,
          quantity: 1,
        ),
      ],
      taxBasisPoints: 1000,
      serviceBasisPoints: 500,
      discountAmount: 1000,
    );
    expect(created.title, 'Nasi Padang Berkah');

    final updated = await repoFirstRun.updateSession(
      id: created.id,
      title: 'Nasi Padang Berkah VIP',
      hostName: 'Ahmad Fauzi',
    );
    expect(updated.title, 'Nasi Padang Berkah VIP');

    // Simulasikan app restart dengan instansiasi repository baru membaca storage yang sama
    final repoSecondRun = LocalBillSessionRepository(storage);
    final reloadedSessions = await repoSecondRun.fetchSessions();

    final persistentSession =
        reloadedSessions.firstWhere((s) => s.id == created.id);
    expect(persistentSession.title, 'Nasi Padang Berkah VIP');
    expect(persistentSession.hostName, 'Ahmad Fauzi');
    expect(persistentSession.participants.single.status, PaymentStatus.paid);
    expect(persistentSession.grandTotalAmount, 114000);
    expect(persistentSession.taxBasisPoints, 1000);
    expect(persistentSession.serviceBasisPoints, 500);
    expect(persistentSession.discountAmount, 1000);

    // Uji penghapusan data
    await repoSecondRun.deleteSession(created.id);
    final afterDelete = await repoSecondRun.fetchSessions();
    expect(afterDelete.any((s) => s.id == created.id), false);
  });

  test('Local session storage is isolated per user and can be cleared',
      () async {
    SharedPreferences.setMockInitialValues({});
    final storage = await SharedPreferences.getInstance();
    final firstUser = LocalBillSessionRepository.forUser(
      preferences: storage,
      userId: 'user-1',
    );
    final secondUser = LocalBillSessionRepository.forUser(
      preferences: storage,
      userId: 'user-2',
    );

    await firstUser.createSession(title: 'Private session', hostName: 'Host');

    expect((await firstUser.fetchSessions()).map((session) => session.title),
        ['Private session']);
    expect(await secondUser.fetchSessions(), isEmpty);

    await firstUser.clearUserData();
    expect(await firstUser.fetchSessions(), isEmpty);
  });

  test('Legacy sessions migrate only to the default user scope', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = await SharedPreferences.getInstance();
    const legacySession = BillSession(
      id: 'legacy',
      title: 'Legacy session',
      hostName: 'Host',
      grandTotalAmount: 100,
      participantCount: 1,
    );
    await storage.setString(
      LocalBillSessionRepository.storageKey,
      jsonEncode([legacySession.toJson()]),
    );

    final otherUser = LocalBillSessionRepository.forUser(
      preferences: storage,
      userId: 'user-2',
    );
    expect(await otherUser.fetchSessions(), isEmpty);
    expect(storage.getString(LocalBillSessionRepository.storageKey), isNotNull);

    final defaultUser = LocalBillSessionRepository(storage);
    expect((await defaultUser.fetchSessions()).single.id, 'legacy');
    expect(storage.getString(LocalBillSessionRepository.storageKey), isNull);
  });
}
