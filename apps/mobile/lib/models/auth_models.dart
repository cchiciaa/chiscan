class AuthUser {
  const AuthUser({
    required this.id,
    required this.name,
    required this.email,
  });

  final String id;
  final String name;
  final String email;

  AuthUser copyWith({
    String? id,
    String? name,
    String? email,
  }) {
    return AuthUser(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'email': email,
    };
  }

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final name = json['name'];
    final email = json['email'];
    if (id is! String ||
        id.isEmpty ||
        name is! String ||
        name.isEmpty ||
        email is! String ||
        email.isEmpty) {
      throw const FormatException(
          'Data JSON AuthUser tidak lengkap atau tipe tidak valid.');
    }
    return AuthUser(id: id, name: name, email: email);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AuthUser &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          email == other.email;

  @override
  int get hashCode => id.hashCode ^ name.hashCode ^ email.hashCode;
}

class AuthSession {
  const AuthSession({
    required this.user,
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
  });

  final AuthUser user;
  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;

  bool isExpiredAt(DateTime now) => !expiresAt.isAfter(now);

  bool get isExpired => isExpiredAt(DateTime.now());

  Duration remainingLifetimeAt(DateTime now) =>
      expiresAt.isAfter(now) ? expiresAt.difference(now) : Duration.zero;

  Duration get remainingLifetime => remainingLifetimeAt(DateTime.now());

  String get maskedToken {
    if (accessToken.length <= 12) return '••••';
    return '${accessToken.substring(0, 6)}••••${accessToken.substring(accessToken.length - 4)}';
  }

  AuthSession copyWith({
    AuthUser? user,
    String? accessToken,
    String? refreshToken,
    DateTime? expiresAt,
  }) {
    return AuthSession(
      user: user ?? this.user,
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      expiresAt: expiresAt ?? this.expiresAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'user': user.toJson(),
      'accessToken': accessToken,
      'refreshToken': refreshToken,
      'expiresAt': expiresAt.toUtc().toIso8601String(),
    };
  }

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    final userRaw = json['user'];
    final accessToken = json['accessToken'];
    final refreshToken = json['refreshToken'];
    final expiresAtRaw = json['expiresAt'];
    if (userRaw is! Map ||
        accessToken is! String ||
        accessToken.isEmpty ||
        refreshToken is! String ||
        refreshToken.isEmpty ||
        expiresAtRaw is! String) {
      throw const FormatException(
          'Data JSON AuthSession tidak lengkap atau tipe tidak valid.');
    }
    final parsedExpiresAt = DateTime.tryParse(expiresAtRaw);
    if (parsedExpiresAt == null) {
      throw const FormatException('Format expiresAt pada AuthSession tidak valid.');
    }
    return AuthSession(
      user: AuthUser.fromJson(Map<String, dynamic>.from(userRaw)),
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAt: parsedExpiresAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AuthSession &&
          runtimeType == other.runtimeType &&
          user == other.user &&
          accessToken == other.accessToken &&
          refreshToken == other.refreshToken &&
          expiresAt == other.expiresAt;

  @override
  int get hashCode =>
      user.hashCode ^
      accessToken.hashCode ^
      refreshToken.hashCode ^
      expiresAt.hashCode;
}

class AuthException implements Exception {
  const AuthException(this.message, {this.code = 'auth_error'});

  final String message;
  final String code;

  @override
  String toString() => 'AuthException($code): $message';
}
