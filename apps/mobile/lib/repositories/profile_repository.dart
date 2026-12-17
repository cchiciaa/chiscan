import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/api_config.dart';
import '../models/user_profile.dart';
import '../services/bill_session_api_client.dart';

abstract interface class ProfileRepository {
  Future<UserProfile> fetchProfile();
  Future<UserProfile> updateProfile(UserProfile profile);
}

/// Implementasi API Repository: bertanggung jawab penuh pada request HTTP ke backend REST API
class ApiProfileRepository implements ProfileRepository {
  ApiProfileRepository({
    http.Client? client,
    String? baseUrl,
    Duration? timeout,
    String? Function()? tokenProvider,
    bool requireValidToken = false,
    bool Function()? isTokenExpired,
  })  : _client = client ?? http.Client(),
        baseUrl = baseUrl ?? ApiConfig.baseUrl,
        _timeout = timeout ?? ApiConfig.requestTimeout,
        _tokenProvider = tokenProvider,
        _requireValidToken = requireValidToken,
        _isTokenExpired = isTokenExpired;

  final http.Client _client;
  final String baseUrl;
  final Duration _timeout;
  final String? Function()? _tokenProvider;
  final bool _requireValidToken;
  final bool Function()? _isTokenExpired;

  Map<String, String> _authHeaders({bool includeContentType = false}) {
    final token = _tokenProvider?.call();
    if (_requireValidToken &&
        (token == null ||
            token.isEmpty ||
            (_isTokenExpired?.call() ?? false))) {
      throw const ApiException(
        'Token akses tidak ada atau sudah kedaluwarsa.',
        401,
      );
    }
    return {
      if (includeContentType) 'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  @override
  Future<UserProfile> fetchProfile() async {
    final response = await withApiTimeout(
      _client.get(
        Uri.parse('$baseUrl/profile'),
        headers: _authHeaders(),
      ),
      _timeout,
    );

    return _processResponse(response, 'Gagal memuat profil dari server');
  }

  @override
  Future<UserProfile> updateProfile(UserProfile profile) async {
    final response = await withApiTimeout(
      _client.put(
        Uri.parse('$baseUrl/profile'),
        headers: _authHeaders(includeContentType: true),
        body: jsonEncode(profile.toJson()),
      ),
      _timeout,
    );

    return _processResponse(response, 'Gagal memperbarui profil di server');
  }

  UserProfile _processResponse(http.Response response, String defaultErrorMessage) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return _parseJsonBody(response.body, response.statusCode);
    } else {
      throw ApiException(
        '$defaultErrorMessage (${response.statusCode})',
        response.statusCode,
      );
    }
  }

  UserProfile _parseJsonBody(String body, int statusCode) {
    try {
      final dynamic decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Format respons server bukan JSON objek.');
      }
      return UserProfile.fromJson(decoded);
    } on FormatException catch (e) {
      throw ApiException('Format data JSON rusak: ${e.message}', statusCode);
    } catch (e) {
      throw ApiException('Terjadi kesalahan pengolahan data: $e', statusCode);
    }
  }
}

/// Implementasi Local Repository via SharedPreferences untuk offline persistence
class LocalProfileRepository implements ProfileRepository {
  LocalProfileRepository([SharedPreferences? preferences])
      : this._(preferences, UserProfile.defaultUserId, UserProfile.defaultProfile);

  LocalProfileRepository.forUser({
    SharedPreferences? preferences,
    required String userId,
    UserProfile? defaultProfile,
  }) : this._(preferences, userId, defaultProfile ?? UserProfile.defaultProfile);

  LocalProfileRepository._(
      this._preferences, this._userId, this._defaultProfile);

  static const String storageKey = 'chiscan_user_profile';
  SharedPreferences? _preferences;
  final String _userId;
  final UserProfile _defaultProfile;
  String get _userStorageKey => '${storageKey}_$_userId';

  Future<SharedPreferences> get _storage async =>
      _preferences ??= await SharedPreferences.getInstance();

  @override
  Future<UserProfile> fetchProfile() async {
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
      await updateProfile(_defaultProfile);
      return _defaultProfile;
    }
    try {
      final decoded = jsonDecode(jsonString) as Map<String, dynamic>;
      return UserProfile.fromJson(decoded);
    } catch (_) {
      return _defaultProfile;
    }
  }

  Future<void> clearUserData() async {
    final prefs = await _storage;
    await prefs.remove(_userStorageKey);
  }

  @override
  Future<UserProfile> updateProfile(UserProfile profile) async {
    final prefs = await _storage;
    await prefs.setString(_userStorageKey, jsonEncode(profile.toJson()));
    return profile;
  }
}

/// Implementasi In-Memory untuk unit testing dan preview cepat
class InMemoryProfileRepository implements ProfileRepository {
  InMemoryProfileRepository({UserProfile? initialProfile})
      : _profile = initialProfile ?? UserProfile.defaultProfile;

  UserProfile _profile;

  @override
  Future<UserProfile> fetchProfile() async => _profile;

  @override
  Future<UserProfile> updateProfile(UserProfile profile) async {
    _profile = profile;
    return _profile;
  }
}
