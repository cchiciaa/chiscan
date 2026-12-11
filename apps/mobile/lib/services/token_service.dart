import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../models/auth_models.dart';

class TokenService {
  TokenService({
    String? signingKey,
    Random? random,
  })  : _signingKey = signingKey ?? _defaultSigningKey,
        _random = random ?? Random.secure();

  static const String _defaultSigningKey = 'chiscan-local-hmac-key-v1';

  final String _signingKey;
  final Random _random;

  String generateSalt({int length = 16}) {
    final bytes = List<int>.generate(length, (_) => _random.nextInt(256));
    return _encodeBase64Url(bytes);
  }

  String hashPassword(
    String password,
    String salt, {
    int iterations = 10000,
  }) {
    final hmac = Hmac(sha256, utf8.encode(password));
    var derived = hmac.convert(utf8.encode(salt)).bytes;
    for (var i = 1; i < iterations; i++) {
      derived = hmac.convert(derived).bytes;
    }
    return _encodeBase64Url(derived);
  }

  bool verifyPassword(
    String password,
    String salt,
    String expectedHash, {
    int iterations = 10000,
  }) {
    final actualHash = hashPassword(password, salt, iterations: iterations);
    return _constantTimeEquals(
      utf8.encode(actualHash),
      utf8.encode(expectedHash),
    );
  }

  String issueAccessToken({
    required AuthUser user,
    DateTime? issuedAt,
    Duration ttl = const Duration(hours: 24),
  }) {
    final now = (issuedAt ?? DateTime.now()).toUtc();
    final iat = now.millisecondsSinceEpoch ~/ 1000;
    final exp = now.add(ttl).millisecondsSinceEpoch ~/ 1000;

    final header = _encodeBase64Url(
      utf8.encode(jsonEncode({'alg': 'HS256', 'typ': 'JWT'})),
    );
    final payload = _encodeBase64Url(
      utf8.encode(
        jsonEncode({
          'sub': user.id,
          'email': user.email,
          'name': user.name,
          'iat': iat,
          'exp': exp,
        }),
      ),
    );

    final signingInput = '$header.$payload';
    final signature = _sign(signingInput);
    return '$signingInput.$signature';
  }

  bool verifyAccessToken(String token, {DateTime? now}) {
    final parts = token.split('.');
    if (parts.length != 3) return false;
    final headerPart = parts[0];
    final payloadPart = parts[1];
    final signaturePart = parts[2];
    if (headerPart.isEmpty || payloadPart.isEmpty || signaturePart.isEmpty) {
      return false;
    }

    final expectedSignature = _sign('$headerPart.$payloadPart');
    if (!_constantTimeEquals(
      utf8.encode(signaturePart),
      utf8.encode(expectedSignature),
    )) {
      return false;
    }

    try {
      final headerJson =
          jsonDecode(utf8.decode(_decodeBase64Url(headerPart))) as dynamic;
      final payloadJson =
          jsonDecode(utf8.decode(_decodeBase64Url(payloadPart))) as dynamic;
      if (headerJson is! Map || payloadJson is! Map) return false;
      if (headerJson['alg'] != 'HS256') return false;

      final sub = payloadJson['sub'];
      final exp = payloadJson['exp'];
      if (sub is! String || sub.isEmpty || exp is! int) return false;

      final currentEpoch =
          (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch ~/ 1000;
      return exp > currentEpoch;
    } catch (_) {
      return false;
    }
  }

  String generateRefreshToken() {
    final bytes = List<int>.generate(32, (_) => _random.nextInt(256));
    return _encodeBase64Url(bytes);
  }

  String _sign(String input) {
    final hmac = Hmac(sha256, utf8.encode(_signingKey));
    return _encodeBase64Url(hmac.convert(utf8.encode(input)).bytes);
  }

  String _encodeBase64Url(List<int> bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');

  List<int> _decodeBase64Url(String input) =>
      base64Url.decode(base64Url.normalize(input));

  bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
