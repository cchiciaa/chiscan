import 'package:flutter/material.dart';

/// Helper terpusat untuk menampilkan umpan balik visual (SnackBar) kepada pengguna,
/// menghilangkan duplikasi kode ScaffoldMessenger.of(context).showSnackBar di berbagai layar.
class UiFeedback {
  UiFeedback._();

  static void showSuccess(BuildContext context, String message, {Key? key}) {
    _showSnackBar(
      context,
      message,
      key: key,
      leading:
          const Icon(Icons.check_circle_outline, color: Colors.white, size: 20),
    );
  }

  static void showError(BuildContext context, String message, {Key? key}) {
    _showSnackBar(
      context,
      message,
      key: key,
      leading: const Icon(Icons.error_outline, color: Colors.white, size: 20),
      backgroundColor: Theme.of(context).colorScheme.error,
    );
  }

  static void showLoading(BuildContext context, String message, {Key? key}) {
    _showSnackBar(
      context,
      message,
      key: key,
      leading: const SizedBox(
        width: 16,
        height: 16,
        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
      ),
      spacing: 12,
      duration: const Duration(milliseconds: 1000),
    );
  }

  static void _showSnackBar(
    BuildContext context,
    String message, {
    required Widget leading,
    Key? key,
    Color? backgroundColor,
    double spacing = 8,
    Duration duration = const Duration(seconds: 4),
  }) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        key: key,
        content: Row(
          children: [
            leading,
            SizedBox(width: spacing),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: backgroundColor,
        duration: duration,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
