import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import '../models/bill_session.dart';

class ApiException implements Exception {
  const ApiException(this.message, [this.statusCode]);

  final String message;
  final int? statusCode;

  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() => 'ApiException: $message (Status: $statusCode)';
}

Future<T> withApiTimeout<T>(Future<T> request, Duration timeout) async {
  try {
    return await request.timeout(timeout);
  } on TimeoutException {
    throw const ApiException('Request timed out.');
  }
}

class BillSessionApiClient {
  BillSessionApiClient({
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

  Future<List<BillSession>> getSessions() async {
    final response = await withApiTimeout(
      _client.get(
        Uri.parse('$baseUrl/sessions'),
        headers: _authHeaders(),
      ),
      _timeout,
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      try {
        final dynamic decoded = jsonDecode(response.body);
        if (decoded is! List) {
          throw const FormatException('Format response bukan JSON array.');
        }
        return decoded
            .map((item) => BillSession.fromJson(item as Map<String, dynamic>))
            .toList();
      } on FormatException catch (e) {
        throw ApiException('JSON rusak atau format tidak valid: ${e.message}',
            response.statusCode);
      } catch (e) {
        throw ApiException(
            'Terjadi kesalahan pengolahan data: $e', response.statusCode);
      }
    } else {
      throw ApiException(
        'Gagal memuat sesi dari server (${response.statusCode})',
        response.statusCode,
      );
    }
  }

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
    final response = await withApiTimeout(
      _client.post(
        Uri.parse('$baseUrl/sessions'),
        headers: _authHeaders(includeContentType: true),
        body: jsonEncode({
          'title': title,
          'hostName': hostName,
          'participants':
              participants?.map((participant) => participant.toJson()).toList(),
          'items': items?.map((item) => item.toJson()).toList(),
          'taxBasisPoints': taxBasisPoints,
          'serviceBasisPoints': serviceBasisPoints,
          'discountAmount': discountAmount,
          if (grandTotalAmount != null) 'grandTotalAmount': grandTotalAmount,
        }),
      ),
      _timeout,
    );

    return _parseSingleSessionResponse(
        response, 'Gagal membuat sesi di server');
  }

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
    final body = <String, dynamic>{
      'title': title,
      'hostName': hostName,
      'participants':
          participants?.map((participant) => participant.toJson()).toList(),
      'items': items?.map((item) => item.toJson()).toList(),
      if (taxBasisPoints != null) 'taxBasisPoints': taxBasisPoints,
      if (serviceBasisPoints != null) 'serviceBasisPoints': serviceBasisPoints,
      if (discountAmount != null) 'discountAmount': discountAmount,
      if (grandTotalAmount != null) 'grandTotalAmount': grandTotalAmount,
    };
    final response = await withApiTimeout(
      _client.put(
        Uri.parse('$baseUrl/sessions/$id'),
        headers: _authHeaders(includeContentType: true),
        body: jsonEncode(body),
      ),
      _timeout,
    );

    return _parseSingleSessionResponse(
        response, 'Gagal memperbarui sesi di server');
  }

  BillSession _parseSingleSessionResponse(
    http.Response response,
    String defaultErrorMessage,
  ) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      try {
        final dynamic decoded = jsonDecode(response.body);
        if (decoded is! Map<String, dynamic>) {
          throw const FormatException('Format response bukan JSON objek.');
        }
        return BillSession.fromJson(decoded);
      } on FormatException catch (e) {
        throw ApiException(
            'Format response server rusak: ${e.message}', response.statusCode);
      } catch (e) {
        throw ApiException(
            'Terjadi kesalahan pengolahan data: $e', response.statusCode);
      }
    }
    throw ApiException(
      '$defaultErrorMessage (${response.statusCode})',
      response.statusCode,
    );
  }

  Future<void> deleteSession(String id) async {
    final response = await withApiTimeout(
      _client.delete(
        Uri.parse('$baseUrl/sessions/$id'),
        headers: _authHeaders(),
      ),
      _timeout,
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        'Gagal menghapus sesi di server (${response.statusCode})',
        response.statusCode,
      );
    }
  }
}
