import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/bill_session.dart';
import '../models/user_profile.dart';
import '../services/bill_session_api_client.dart';

abstract interface class BillSessionRepository {
  Future<List<BillSession>> fetchSessions();
  Future<BillSession> createSession({
    required String title,
    required String hostName,
    List<BillParticipant>? participants,
    List<BillItem>? items,
    int taxBasisPoints = 0,
    int serviceBasisPoints = 0,
    int discountAmount = 0,
  });
  Future<BillSession> updateSession({
    required String id,
    required String title,
    required String hostName,
    List<BillParticipant>? participants,
    List<BillItem>? items,
    int? taxBasisPoints,
    int? serviceBasisPoints,
    int? discountAmount,
  });
  Future<void> deleteSession(String id);
}

class LocalBillSessionRepository implements BillSessionRepository {
  LocalBillSessionRepository([SharedPreferences? preferences])
      : this._(preferences, UserProfile.defaultUserId);

  LocalBillSessionRepository.forUser({
    SharedPreferences? preferences,
    required String userId,
  }) : this._(preferences, userId);

  LocalBillSessionRepository._(this._preferences, this._userId);

  static const String storageKey = 'chiscan_bill_sessions';
  SharedPreferences? _preferences;
  final String _userId;
  String get _userStorageKey => '${storageKey}_$_userId';

  Future<SharedPreferences> get _storage async =>
      _preferences ??= await SharedPreferences.getInstance();

  @override
  Future<List<BillSession>> fetchSessions() async {
    final prefs = await _storage;
    var jsonString = prefs.getString(_userStorageKey);
    if (jsonString == null && _userId == UserProfile.defaultUserId) {
      jsonString = prefs.getString(storageKey);
      if (jsonString != null) {
        await prefs.setString(_userStorageKey, jsonString);
        await prefs.remove(storageKey);
      }
    }
    if (jsonString == null) {
      await _saveSessions(prefs, const []);
      return const [];
    }
    try {
      final List<dynamic> decoded = jsonDecode(jsonString) as List<dynamic>;
      return decoded
          .map((item) => BillSession.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> clearUserData() async {
    final prefs = await _storage;
    await prefs.remove(_userStorageKey);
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
  }) async {
    final prefs = await _storage;
    final sessions = (await fetchSessions()).toList();
    final savedParticipants = participants ?? const [];
    final savedItems = items ?? const [];
    final subtotal = savedItems.fold<int>(0, (sum, item) => sum + item.totalPrice);
    final newSession = _withCalculatedTotal(BillSession(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      title: title,
      hostName: hostName,
      grandTotalAmount: subtotal,
      participantCount: savedParticipants.length,
      participants: savedParticipants,
      items: savedItems,
      taxBasisPoints: taxBasisPoints,
      serviceBasisPoints: serviceBasisPoints,
      discountAmount: discountAmount,
    ));
    sessions.insert(0, newSession);
    await _saveSessions(prefs, sessions);
    return newSession;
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
  }) async {
    final prefs = await _storage;
    final sessions = (await fetchSessions()).toList();
    final index = sessions.indexWhere((s) => s.id == id);
    if (index == -1) {
      throw Exception('Sesi tidak ditemukan.');
    }
    final savedParticipants = participants ?? sessions[index].participants;
    final savedItems = items ?? sessions[index].items;
    final updated = _withCalculatedTotal(
      sessions[index].copyWith(
        title: title,
        hostName: hostName,
        participants: savedParticipants,
        items: savedItems,
        participantCount: savedParticipants.length,
        taxBasisPoints: taxBasisPoints,
        serviceBasisPoints: serviceBasisPoints,
        discountAmount: discountAmount,
      ),
      preserveStoredTotalWhenEmpty: items == null && savedItems.isEmpty,
    );
    sessions[index] = updated;
    await _saveSessions(prefs, sessions);
    return updated;
  }

  @override
  Future<void> deleteSession(String id) async {
    final prefs = await _storage;
    final sessions = (await fetchSessions()).toList();
    sessions.removeWhere((s) => s.id == id);
    await _saveSessions(prefs, sessions);
  }

  Future<void> _saveSessions(SharedPreferences prefs, List<BillSession> sessions) async {
    final raw = jsonEncode(sessions.map((s) => s.toJson()).toList());
    await prefs.setString(_userStorageKey, raw);
  }
}

BillSession _withCalculatedTotal(
  BillSession session, {
  bool preserveStoredTotalWhenEmpty = false,
}) {
  if (preserveStoredTotalWhenEmpty && session.items.isEmpty) return session;
  final subtotal = session.subtotalAmount;
  final total = subtotal +
      (subtotal * session.taxBasisPoints ~/ 10000) +
      (subtotal * session.serviceBasisPoints ~/ 10000) -
      session.discountAmount;
  return session.copyWith(grandTotalAmount: total);
}

class InMemoryBillSessionRepository implements BillSessionRepository {
  InMemoryBillSessionRepository({List<BillSession>? initialSessions})
      : _sessions = initialSessions ?? [];

  final List<BillSession> _sessions;

  @override
  Future<List<BillSession>> fetchSessions() async => List.unmodifiable(_sessions);

  @override
  Future<BillSession> createSession({
    required String title,
    required String hostName,
    List<BillParticipant>? participants,
    List<BillItem>? items,
    int taxBasisPoints = 0,
    int serviceBasisPoints = 0,
    int discountAmount = 0,
  }) async {
    final savedParticipants = participants ?? const [];
    final savedItems = items ?? const [];
    final subtotal = savedItems.fold<int>(0, (sum, item) => sum + item.totalPrice);
    final session = _withCalculatedTotal(BillSession(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      title: title,
      hostName: hostName,
      grandTotalAmount: subtotal,
      participantCount: savedParticipants.length,
      participants: savedParticipants,
      items: savedItems,
      taxBasisPoints: taxBasisPoints,
      serviceBasisPoints: serviceBasisPoints,
      discountAmount: discountAmount,
    ));
    _sessions.insert(0, session);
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
  }) async {
    final index = _sessions.indexWhere((s) => s.id == id);
    if (index == -1) throw Exception('Sesi tidak ditemukan.');
    final savedParticipants = participants ?? _sessions[index].participants;
    final savedItems = items ?? _sessions[index].items;
    final updated = _withCalculatedTotal(
      _sessions[index].copyWith(
        title: title,
        hostName: hostName,
        participants: savedParticipants,
        items: savedItems,
        participantCount: savedParticipants.length,
        taxBasisPoints: taxBasisPoints,
        serviceBasisPoints: serviceBasisPoints,
        discountAmount: discountAmount,
      ),
      preserveStoredTotalWhenEmpty: items == null && savedItems.isEmpty,
    );
    _sessions[index] = updated;
    return updated;
  }

  @override
  Future<void> deleteSession(String id) async {
    _sessions.removeWhere((s) => s.id == id);
  }
}

class ApiBillSessionRepository implements BillSessionRepository {
  ApiBillSessionRepository({BillSessionApiClient? apiClient})
      : _apiClient = apiClient ?? BillSessionApiClient();

  final BillSessionApiClient _apiClient;

  @override
  Future<List<BillSession>> fetchSessions() => _apiClient.getSessions();

  @override
  Future<BillSession> createSession({
    required String title,
    required String hostName,
    List<BillParticipant>? participants,
    List<BillItem>? items,
    int taxBasisPoints = 0,
    int serviceBasisPoints = 0,
    int discountAmount = 0,
  }) =>
      _apiClient.createSession(
        title: title,
        hostName: hostName,
        participants: participants,
        items: items,
        taxBasisPoints: taxBasisPoints,
        serviceBasisPoints: serviceBasisPoints,
        discountAmount: discountAmount,
      );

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
  }) =>
      _apiClient.updateSession(
        id: id,
        title: title,
        hostName: hostName,
        participants: participants,
        items: items,
        taxBasisPoints: taxBasisPoints,
        serviceBasisPoints: serviceBasisPoints,
        discountAmount: discountAmount,
      );

  @override
  Future<void> deleteSession(String id) => _apiClient.deleteSession(id);
}
