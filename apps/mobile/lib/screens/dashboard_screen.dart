import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/auth_models.dart';
import '../models/bill_session.dart';
import '../models/user_profile.dart';
import '../providers/auth_provider.dart';
import '../providers/bill_session_provider.dart';
import '../providers/profile_provider.dart';
import '../utils/currency_formatter.dart';
import '../utils/ui_feedback.dart';
import '../widgets/adaptive_container.dart';
import 'create_session_screen.dart';
import 'profile_screen.dart';
import 'session_detail_screen.dart';

enum _SessionFilter { all, unpaid, settled }

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  _SessionFilter _filter = _SessionFilter.all;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _confirmLogout(BuildContext context) async {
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
            key: const Key('confirm-logout-button'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      await ref.read(authProvider.notifier).logout();
    }
  }

  Future<void> _confirmAndDelete(BuildContext context, BillSession session) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Sesi?'),
        content: Text('Hapus sesi "${session.title}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            key: const Key('confirm-delete-button'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      UiFeedback.showLoading(context, 'Menghapus sesi "${session.title}"...');
      final success =
          await ref.read(billSessionsProvider.notifier).deleteSession(session.id);
      if (!context.mounted) return;
      if (success) {
        UiFeedback.showSuccess(
            context, 'Sesi "${session.title}" berhasil dihapus.');
      } else {
        final error = ref.read(billSessionsProvider).error;
        UiFeedback.showError(
          context,
          error is AuthException
              ? error.message
              : 'Gagal menghapus sesi "${session.title}".',
        );
      }
    }
  }

  bool _isSessionSettled(BillSession session) {
    if (session.participants.isEmpty) return false;
    return session.participants
        .every((participant) => participant.status == PaymentStatus.paid);
  }

  List<BillSession> _applyFilters(List<BillSession> items) {
    final query = _searchQuery.trim().toLowerCase();
    return items.where((session) {
      final matchesQuery = query.isEmpty ||
          session.title.toLowerCase().contains(query) ||
          session.hostName.toLowerCase().contains(query);
      if (!matchesQuery) return false;
      return switch (_filter) {
        _SessionFilter.all => true,
        _SessionFilter.settled => _isSessionSettled(session),
        _SessionFilter.unpaid => !_isSessionSettled(session),
      };
    }).toList();
  }

  String _buildQuickReminder(BillSession session, UserProfile? profile) {
    final transferInfo = profile != null && profile.accountNumber.isNotEmpty
        ? 'Transfer ke: ${profile.bankName} ${profile.accountNumber} a.n. ${profile.name}'
        : 'Silakan transfer ke rekening host.';
    return '''
🧾 Pengingat Tagihan: ${session.title}
Host: ${session.hostName}
Total: ${formatRupiah(session.calculatedGrandTotal)}
Peserta: ${session.participantCount} orang
$transferInfo
''';
  }

  String _formatExpiryClock(DateTime expiresAt) {
    final local = expiresAt.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    final second = local.second.toString().padLeft(2, '0');
    return '$hour:$minute:$second';
  }

  Future<void> _handleRefreshToken(BuildContext context) async {
    final ok = await ref.read(authProvider.notifier).refreshSession();
    if (!context.mounted) return;
    if (ok) {
      UiFeedback.showSuccess(context, 'Token sesi berhasil diperbarui.');
    } else {
      UiFeedback.showError(context, 'Gagal memperbarui token sesi.');
    }
  }

  Widget _buildTokenStatusBar(BuildContext context, AuthSession session) {
    final expired = session.isExpired;
    final colorScheme = Theme.of(context).colorScheme;
    final bgColor = expired
        ? colorScheme.errorContainer
        : colorScheme.secondaryContainer.withValues(alpha: 0.65);
    final fgColor =
        expired ? colorScheme.onErrorContainer : colorScheme.onSecondaryContainer;
    void onRefreshPressed() => _handleRefreshToken(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Card(
        key: const Key('dashboard-token-status-card'),
        elevation: 0,
        margin: EdgeInsets.zero,
        color: bgColor,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Icon(
                expired ? Icons.gpp_bad_outlined : Icons.verified_user_outlined,
                size: 18,
                color: fgColor,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  expired
                      ? 'Token kedaluwarsa — aksi terkunci'
                      : 'Token API aktif • berlaku s.d. ${_formatExpiryClock(session.expiresAt)}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: fgColor,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (expired)
                FilledButton(
                  key: const Key('dashboard-refresh-token-button'),
                  onPressed: onRefreshPressed,
                  child: const Text('Perbarui'),
                )
              else
                TextButton(
                  key: const Key('dashboard-refresh-token-button'),
                  onPressed: onRefreshPressed,
                  child: const Text('Perbarui'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sessions = ref.watch(billSessionsProvider);
    final profile = ref.watch(profileProvider).valueOrNull;
    final authSession = ref.watch(authProvider).valueOrNull;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sesi Tagihan'),
        actions: [
          IconButton(
            key: const Key('open-profile-button'),
            icon: const Icon(Icons.account_circle_outlined),
            tooltip: 'Profil Pengguna',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ProfileScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Muat ulang data',
            onPressed: () => ref.read(billSessionsProvider.notifier).retry(),
          ),
          IconButton(
            key: const Key('logout-button'),
            icon: const Icon(Icons.logout_outlined),
            tooltip: 'Keluar',
            onPressed: () => _confirmLogout(context),
          ),
        ],
      ),
      floatingActionButton: Semantics(
        button: true,
        label: 'Buat sesi tagihan baru',
        child: FloatingActionButton.extended(
          key: const Key('add-session-fab'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const CreateSessionScreen()),
          ),
          icon: const Icon(Icons.add),
          label: const Text('Buat Sesi Baru'),
        ),
      ),
      body: SafeArea(
        child: AdaptiveContainer(
          maxWidth: 800,
          child: Column(
            children: [
              if (authSession != null)
                _buildTokenStatusBar(context, authSession),
              Expanded(
                child: sessions.when(
            loading: () => const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Memuat sesi tagihan...',
                      style: TextStyle(color: Colors.grey)),
                ],
              ),
            ),
            error: (error, _) => _ErrorState(
              onRetry: () => ref.read(billSessionsProvider.notifier).retry(),
            ),
            data: (items) {
              if (items.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.receipt_long_outlined,
                            size: 64, color: Colors.grey.shade400),
                        const SizedBox(height: 16),
                        const Text(
                          'Belum ada sesi tagihan.',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w500),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Tekan tombol "Buat Sesi Baru" di bawah untuk memulai split bill bersama teman.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: Colors.grey.shade600, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                );
              }

              final filteredItems = _applyFilters(items);
              return RefreshIndicator(
                onRefresh: () =>
                    ref.read(billSessionsProvider.notifier).retry(),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                  children: [
                    _buildSummaryBanner(context, items, profile),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('dashboard-search-field'),
                      controller: _searchController,
                      onChanged: (value) =>
                          setState(() => _searchQuery = value),
                      decoration: InputDecoration(
                        hintText: 'Cari nama sesi atau host...',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                tooltip: 'Hapus pencarian',
                                icon: const Icon(Icons.clear),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                        isDense: true,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: Text('Semua (${items.length})'),
                          selected: _filter == _SessionFilter.all,
                          onSelected: (_) =>
                              setState(() => _filter = _SessionFilter.all),
                        ),
                        ChoiceChip(
                          label: const Text('Belum Lunas'),
                          selected: _filter == _SessionFilter.unpaid,
                          onSelected: (_) =>
                              setState(() => _filter = _SessionFilter.unpaid),
                        ),
                        ChoiceChip(
                          label: const Text('Lunas'),
                          selected: _filter == _SessionFilter.settled,
                          onSelected: (_) =>
                              setState(() => _filter = _SessionFilter.settled),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (filteredItems.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 32),
                        child: Center(
                          child: Text(
                            'Tidak ada sesi yang cocok dengan filter.',
                            style: TextStyle(color: Colors.grey),
                          ),
                        ),
                      )
                    else
                      ...filteredItems.map(
                        (session) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _buildSessionCard(context, session, profile),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryBanner(
    BuildContext context,
    List<BillSession> items,
    UserProfile? profile,
  ) {
    final totalBill = items.fold<int>(
      0,
      (sum, session) => sum + session.calculatedGrandTotal,
    );
    final totalParticipants = items.fold<int>(
      0,
      (sum, session) => sum + session.participants.length,
    );
    final paidParticipants = items.fold<int>(
      0,
      (sum, session) =>
          sum +
          session.participants
              .where((participant) => participant.status == PaymentStatus.paid)
              .length,
    );

    return Card(
      elevation: 0,
      color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.55),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Ringkasan Tagihan',
                        style: TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        formatRupiah(totalBill),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${items.length} sesi',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    if (totalParticipants > 0)
                      Text(
                        '$paidParticipants/$totalParticipants peserta lunas',
                        style: const TextStyle(fontSize: 12),
                      ),
                  ],
                ),
              ],
            ),
            if (profile != null && profile.accountNumber.isNotEmpty) ...[
              const SizedBox(height: 8),
              InkWell(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const ProfileScreen()),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.account_balance_outlined, size: 15),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Rekening Host: ${profile.bankName} • ${profile.accountNumber}',
                        style: const TextStyle(fontSize: 12),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSessionCard(
    BuildContext context,
    BillSession session,
    UserProfile? profile,
  ) {
    final totalAmount = session.calculatedGrandTotal;
    final totalParticipants = session.participants.length;
    final paidCount = session.participants
        .where((participant) => participant.status == PaymentStatus.paid)
        .length;
    final settled = _isSessionSettled(session);

    return Card(
      elevation: 1,
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        label:
            'Kartu sesi ${session.title}, dipimpin host ${session.hostName}, total ${formatRupiah(totalAmount)}',
        child: InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => SessionDetailScreen(session: session),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 10, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const CircleAvatar(
                      child: Icon(Icons.receipt_long),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            session.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Host: ${session.hostName} • ${session.participantCount} orang',
                            style: TextStyle(
                              color: Colors.grey.shade700,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          formatRupiah(totalAmount),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                        if (totalParticipants > 0) ...[
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: settled
                                  ? Colors.green.shade100
                                  : Colors.orange.shade100,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              settled
                                  ? 'Lunas'
                                  : '$paidCount/$totalParticipants lunas',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: settled
                                    ? Colors.green.shade900
                                    : Colors.orange.shade900,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
                if (totalParticipants > 0) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: paidCount / totalParticipants,
                      minHeight: 5,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text(
                      session.items.isEmpty
                          ? 'Bagi rata'
                          : '${session.items.length} item pesanan',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const Spacer(),
                    IconButton(
                      key: Key('notify-session-${session.id}'),
                      icon: const Icon(Icons.notifications_active_outlined,
                          size: 20, color: Colors.teal),
                      tooltip: 'Kirim Pengingat',
                      onPressed: () {
                        final reminder = _buildQuickReminder(session, profile);
                        Clipboard.setData(ClipboardData(text: reminder));
                        if (context.mounted) {
                          UiFeedback.showSuccess(
                            context,
                            'Pengingat "${session.title}" disalin. Tempelkan ke aplikasi pesan.',
                          );
                        }
                      },
                    ),
                    IconButton(
                      key: Key('edit-session-${session.id}'),
                      icon: const Icon(Icons.edit_outlined, size: 20),
                      tooltip: 'Ubah Sesi',
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              CreateSessionScreen(sessionToEdit: session),
                        ),
                      ),
                    ),
                    IconButton(
                      key: Key('delete-session-${session.id}'),
                      icon: const Icon(Icons.delete_outline,
                          size: 20, color: Colors.redAccent),
                      tooltip: 'Hapus Sesi',
                      onPressed: () => _confirmAndDelete(context, session),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_outlined,
                size: 64, color: Theme.of(context).colorScheme.error),
            const SizedBox(height: 16),
            const Text(
              'Sesi tagihan gagal dimuat.',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Terjadi kendala saat menghubungkan ke backend atau memuat data lokal.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey, fontSize: 13),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Coba Lagi'),
            ),
          ],
        ),
      ),
    );
  }
}
