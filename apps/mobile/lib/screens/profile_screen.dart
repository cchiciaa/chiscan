import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/auth_models.dart';
import '../providers/auth_provider.dart';
import '../providers/profile_provider.dart';
import '../services/app_logger.dart';
import '../services/token_service.dart';
import '../utils/ui_feedback.dart';
import '../widgets/adaptive_container.dart';
import '../widgets/profile_form.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _showLogsDialog(BuildContext context) async {
    final logs = await AppLogger.readLogs();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Log Aplikasi'),
        content: SizedBox(
          width: 420,
          height: 320,
          child: logs.isEmpty
              ? const Center(child: Text('Belum ada catatan log.'))
              : ListView.separated(
                  itemCount: logs.length,
                  separatorBuilder: (_, __) => const Divider(height: 12),
                  itemBuilder: (_, index) => SelectableText(
                    logs[index],
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
        ),
        actions: [
          if (logs.isNotEmpty)
            TextButton(
              onPressed: () async {
                await AppLogger.clear();
                if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                if (context.mounted) {
                  UiFeedback.showSuccess(context, 'Log aplikasi dibersihkan.');
                }
              },
              child: const Text('Bersihkan'),
            ),
          if (logs.isNotEmpty)
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: logs.join('\n')));
                UiFeedback.showSuccess(context, 'Log disalin ke clipboard.');
              },
              child: const Text('Salin'),
            ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari Akun?'),
        content: const Text(
          'Sesi login dan token aktif akan dihapus dari perangkat.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            key: const Key('confirm-profile-logout-button'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ref.read(authProvider.notifier).logout();
      if (context.mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    }
  }

  String _formatExpiry(DateTime expiresAt) {
    final local = expiresAt.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    final second = local.second.toString().padLeft(2, '0');
    return '$day/$month/${local.year} $hour:$minute:$second';
  }

  String _formatRemaining(AuthSession session) {
    final remaining = session.remainingLifetime;
    if (remaining <= Duration.zero) {
      return 'Status: Sudah kedaluwarsa — perbarui token untuk melanjutkan aksi';
    }
    if (remaining.inHours >= 1) {
      final mins = remaining.inMinutes % 60;
      return 'Sisa umur: ${remaining.inHours} jam $mins menit';
    }
    if (remaining.inMinutes >= 1) {
      return 'Sisa umur: ${remaining.inMinutes} menit';
    }
    return 'Sisa umur: ${remaining.inSeconds} detik';
  }

  Widget _buildSecurityCard(
    BuildContext context,
    WidgetRef ref,
    AuthSession session,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final expired = session.isExpired;
    return Card(
      key: const Key('profile-security-card'),
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.verified_user_outlined, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Keamanan & Sesi Login',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: expired ? Colors.red.shade100 : Colors.green.shade100,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    expired ? 'Token Kedaluwarsa' : 'Token Aktif',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color:
                          expired ? Colors.red.shade900 : Colors.green.shade900,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Akun: ${session.user.email}',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 4),
            Text(
              'Token: ${session.maskedToken}',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 2),
            Text(
              'Berlaku hingga ${_formatExpiry(session.expiresAt)}',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 2),
            Text(
              _formatRemaining(session),
              style: TextStyle(
                fontSize: 12,
                color: expired ? colorScheme.error : Colors.teal.shade700,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const Key('copy-token-button'),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: session.accessToken));
                    UiFeedback.showSuccess(
                      context,
                      'Token akses disalin ke clipboard.',
                    );
                  },
                  icon: const Icon(Icons.copy_outlined, size: 18),
                  label: const Text('Salin Token'),
                ),
                OutlinedButton.icon(
                  key: const Key('verify-token-button'),
                  onPressed: () {
                    final valid = TokenService()
                        .verifyAccessToken(session.accessToken);
                    if (valid) {
                      UiFeedback.showSuccess(
                        context,
                        'Token HS256 valid dan masih aktif.',
                      );
                    } else {
                      UiFeedback.showError(
                        context,
                        'Token tidak valid atau sudah kedaluwarsa.',
                      );
                    }
                  },
                  icon: const Icon(Icons.verified_outlined, size: 18),
                  label: const Text('Verifikasi Token'),
                ),
                OutlinedButton.icon(
                  key: const Key('refresh-token-button'),
                  onPressed: () async {
                    final refreshed =
                        await ref.read(authProvider.notifier).refreshSession();
                    if (!context.mounted) return;
                    if (refreshed) {
                      UiFeedback.showSuccess(
                        context,
                        'Token sesi berhasil diperbarui.',
                      );
                    } else {
                      UiFeedback.showError(
                        context,
                        'Gagal memperbarui token sesi.',
                      );
                    }
                  },
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Perbarui Token'),
                ),
                OutlinedButton.icon(
                  key: const Key('profile-logout-button'),
                  onPressed: () => _confirmLogout(context, ref),
                  icon: const Icon(Icons.logout_outlined, size: 18),
                  label: const Text('Keluar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);
    final authSession = ref.watch(authProvider).valueOrNull;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profil Pengguna'),
        actions: [
          IconButton(
            key: const Key('open-logs-button'),
            icon: const Icon(Icons.article_outlined),
            tooltip: 'Lihat Log Aplikasi',
            onPressed: () => _showLogsDialog(context),
          ),
        ],
      ),
      body: SafeArea(
        child: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          behavior: HitTestBehavior.opaque,
          child: AdaptiveContainer(
            maxWidth: 640,
            child: profileAsync.when(
              loading: () => const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('Memuat data profil...',
                        style: TextStyle(color: Colors.grey)),
                  ],
                ),
              ),
              error: (error, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.person_off_outlined,
                          size: 56, color: Colors.redAccent),
                      const SizedBox(height: 16),
                      const Text('Gagal memuat profil pengguna.'),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: () =>
                            ref.read(profileProvider.notifier).retry(),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Coba Lagi'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (profile) => ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                children: [
                  ProfileForm(
                    initialProfile: profile,
                    onSavedSuccessfully: () {},
                  ),
                  if (authSession != null) ...[
                    const SizedBox(height: 24),
                    _buildSecurityCard(context, ref, authSession),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
