import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppLogger {
  AppLogger._();

  static const _logKey = 'chiscan_runtime_logs';
  static const _maxEntries = 200;

  static final RegExp _bearerPattern =
      RegExp(r'Bearer\s+[A-Za-z0-9\-._~+/]+=*', caseSensitive: false);
  static final RegExp _secretFieldPattern = RegExp(
    r'\b(access_?token|refresh_?token|token|password)\s*([:=])\s*([^\s,;]+)',
    caseSensitive: false,
  );
  static final RegExp _emailPattern =
      RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}');
  static final RegExp _longDigitsPattern = RegExp(r'\b\d{8,}\b');

  static String sanitize(String input) {
    return input
        .replaceAll(_bearerPattern, 'Bearer [REDACTED]')
        .replaceAllMapped(
          _secretFieldPattern,
          (match) => '${match.group(1)}${match.group(2)}[REDACTED]',
        )
        .replaceAll(_emailPattern, '[REDACTED_EMAIL]')
        .replaceAll(_longDigitsPattern, '[REDACTED_NUMBER]');
  }

  static Future<void> info(String message) => _write('INFO', message);
  static Future<void> warning(String message) => _write('WARNING', message);
  static Future<void> error(
    String message, [
    Object? error,
    StackTrace? stackTrace,
  ]) {
    final detail = [
      message,
      if (error != null) 'error=$error',
      if (stackTrace != null) 'stack=$stackTrace',
    ].join(' | ');
    return _write('ERROR', detail);
  }

  static Future<void> _write(String level, String message) async {
    final timestamp = DateTime.now().toIso8601String();
    final safeMessage = sanitize(message);
    final entry = '[$timestamp][$level] $safeMessage';
    debugPrint(entry);
    try {
      final preferences = await SharedPreferences.getInstance();
      final entries = preferences.getStringList(_logKey) ?? <String>[];
      entries.insert(0, entry);
      await preferences.setStringList(
        _logKey,
        entries.take(_maxEntries).toList(),
      );
    } catch (_) {
      // Abaikan kegagalan persistence log pada lingkungan test terisolasi.
    }
  }

  static Future<List<String>> readLogs() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      return preferences.getStringList(_logKey) ?? const [];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> clear() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.remove(_logKey);
    } catch (_) {}
  }
}
