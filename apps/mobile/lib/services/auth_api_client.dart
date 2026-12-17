import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/auth_models.dart';
import 'bill_session_api_client.dart';

class AuthApiClient {
  AuthApiClient({
    http.Client? client,
    String? baseUrl,
    Duration? timeout,
  })  : _client = client ?? http.Client(),
        baseUrl = baseUrl ?? ApiConfig.baseUrl,
        _timeout = timeout ?? ApiConfig.requestTimeout;

  static const Map<String, String> _jsonHeaders = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  final http.Client _client;
  final String baseUrl;
  final Duration _timeout;

  Future<AuthSession> login({
    required String email,
    required String password,
  }) async {
    final response = await withApiTimeout(
      _client.post(
        Uri.parse('$baseUrl/auth/login'),
        headers: _jsonHeaders,
        body: jsonEncode({
          'email': email.trim(),
          'password': password,
        }),
      ),
      _timeout,
    );

    return _parseSessionResponse(response, 'Gagal masuk ke akun');
  }

  Future<AuthSession> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final response = await withApiTimeout(
      _client.post(
        Uri.parse('$baseUrl/auth/register'),
        headers: _jsonHeaders,
        body: jsonEncode({
          'name': name.trim(),
          'email': email.trim(),
          'password': password,
        }),
      ),
      _timeout,
    );

    return _parseSessionResponse(response, 'Gagal mendaftarkan akun');
  }

  Future<AuthSession> refreshToken({required String refreshToken}) async {
    final response = await withApiTimeout(
      _client.post(
        Uri.parse('$baseUrl/auth/refresh'),
        headers: _jsonHeaders,
        body: jsonEncode({'refreshToken': refreshToken}),
      ),
      _timeout,
    );

    return _parseSessionResponse(response, 'Gagal memperbarui token sesi');
  }

  Future<AuthSession> verifyToken({required String accessToken}) async {
    final trimmed = accessToken.trim();
    final response = await withApiTimeout(
      _client.post(
        Uri.parse('$baseUrl/auth/verify-token'),
        headers: {
          'Accept': 'application/json',
          if (trimmed.isNotEmpty) 'Authorization': 'Bearer $trimmed',
        },
      ),
      _timeout,
    );

    return _parseSessionResponse(response, 'Token tidak valid atau kedaluwarsa');
  }

  Future<void> logout({required String accessToken}) async {
    final response = await withApiTimeout(
      _client.post(
        Uri.parse('$baseUrl/auth/logout'),
        headers: {
          'Accept': 'application/json',
          if (accessToken.isNotEmpty) 'Authorization': 'Bearer $accessToken',
        },
      ),
      _timeout,
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        'Gagal keluar dari sesi server (${response.statusCode})',
        response.statusCode,
      );
    }
  }

  AuthSession _parseSessionResponse(
    http.Response response,
    String defaultErrorMessage,
  ) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      try {
        final dynamic decoded = jsonDecode(response.body);
        if (decoded is! Map<String, dynamic>) {
          throw const FormatException('Format response bukan JSON objek.');
        }
        return AuthSession.fromJson(decoded);
      } on FormatException catch (e) {
        throw ApiException(
          'Format data JSON rusak: ${e.message}',
          response.statusCode,
        );
      } catch (e) {
        throw ApiException(
          'Terjadi kesalahan pengolahan data: $e',
          response.statusCode,
        );
      }
    }
    throw ApiException(
      '$defaultErrorMessage (${response.statusCode})',
      response.statusCode,
    );
  }
}
