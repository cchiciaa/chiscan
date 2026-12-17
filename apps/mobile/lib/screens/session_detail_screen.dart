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

class SessionDetailScreen extends ConsumerStatefulWidget {
  const SessionDetailScreen({super.key, required this.session});

  final BillSession session;

  @override
  ConsumerState<SessionDetailScreen> createState() =>
      _SessionDetailScreenState();
}

class _SessionDetailScreenState extends ConsumerState<SessionDetailScreen> {
  late BillSession _session;
  bool _isUpdatingPaymentStatus = false;

  List<BillParticipant> get _participants => _session.participants;
  List<BillItem> get _items => _session.items;
  int get _grandTotal => _session.calculatedGrandTotal;
  List<BillShare> get _shares => _session.calculateShares();

  @override
  void initState() {
    super.initState();
    _session = widget.session;
  }

  Future<void> _saveParticipants(List<BillParticipant> updatedParticipants) async {
    if (_isUpdatingPaymentStatus) return;
    final updatedSession = _session.copyWith(participants: updatedParticipants);

    setState(() => _isUpdatingPaymentStatus = true);
    try {
      ref.read(authProvider.notifier).ensureValidSessionForAction();
      await ref.read(billSessionRepositoryProvider).updateSession(
            id: _session.id,
            title: _session.title,
            hostName: _session.hostName,
            participants: updatedParticipants,
            items: _items.isEmpty ? null : _items,
            taxBasisPoints: _session.taxBasisPoints,
            serviceBasisPoints: _session.serviceBasisPoints,
            discountAmount: _session.discountAmount,
            grandTotalAmount: _items.isEmpty ? _grandTotal : null,
          );
      if (!mounted) return;
      setState(() => _session = updatedSession);
      ref.invalidate(billSessionsProvider);
    } catch (error) {
      if (mounted) {
        UiFeedback.showError(
          context,
          error is AuthException
              ? error.message
              : 'Gagal menyimpan status pembayaran: $error',
        );
      }
    } finally {
      if (mounted) setState(() => _isUpdatingPaymentStatus = false);
    }
  }

  Future<void> _togglePaymentStatus(BillParticipant participant) async {
    final nextStatus = switch (participant.status) {
      PaymentStatus.pending => PaymentStatus.paid,
      PaymentStatus.paid => PaymentStatus.unpaid,
      PaymentStatus.unpaid => PaymentStatus.pending,
    };
    final updatedParticipants = _participants
        .map((current) => current.id == participant.id
            ? current.copyWith(status: nextStatus)
            : current)
        .toList();
    await _saveParticipants(updatedParticipants);
  }

  Future<void> _markAllPaid() async {
    final updatedParticipants = _participants
        .map((participant) => participant.copyWith(status: PaymentStatus.paid))
        .toList();
    await _saveParticipants(updatedParticipants);
    if (mounted) {
      UiFeedback.showSuccess(context, 'Semua peserta ditandai lunas.');
    }
  }

  Future<void> _editSession() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => CreateSessionScreen(sessionToEdit: _session),
      ),
    );
    if (changed == true && mounted) {
      try {
        final sessions =
            await ref.read(billSessionRepositoryProvider).fetchSessions();
        final latest = sessions.where((item) => item.id == _session.id);
        if (latest.isNotEmpty && mounted) {
          setState(() => _session = latest.first);
        }
      } catch (_) {}
    }
  }

  Future<void> _sendNotification(UserProfile? profile) async {
    await Clipboard.setData(ClipboardData(text: _buildReminderText(profile)));
    if (!mounted) return;
    UiFeedback.showSuccess(
      context,
      'Pengingat tagihan berhasil disalin. Tempelkan ke WhatsApp atau aplikasi pesan.',
    );
  }

  String _buildReminderText(UserProfile? profile) {
    final shares = _shares;
    final breakdown = shares.isEmpty
        ? 'Peserta: belum ada data'
        : shares.map((share) {
            final statusTag = share.participant.status == PaymentStatus.paid
                ? ' [LUNAS]'
                : '';
            return '- ${share.participant.name}: ${formatRupiah(share.amount)}$statusTag';
          }).join('\n');

    final feeDetails = _items.isNotEmpty
        ? '\nSubtotal: ${formatRupiah(_session.subtotalAmount)}'
            ' | Pajak: ${formatRupiah(_session.taxAmount)}'
            ' | Layanan: ${formatRupiah(_session.serviceAmount)}'
            ' | Diskon: ${formatRupiah(_session.discountAmount)}'
        : '';

    final transferInfo = profile != null && profile.accountNumber.isNotEmpty
        ? 'Transfer ke: ${profile.bankName} ${profile.accountNumber} a.n. ${profile.name}'
        : 'Silakan transfer ke rekening host.';

    return '''
🧾 *Ringkasan Tagihan: ${_session.title}*
Host: ${_session.hostName}$feeDetails
Total: ${formatRupiah(_grandTotal)}

Rincian per orang:
$breakdown

$transferInfo
Terima kasih!''';
  }

  void _copySummary(UserProfile? profile) {
    Clipboard.setData(ClipboardData(text: _buildReminderText(profile)));
    UiFeedback.showSuccess(context, 'Ringkasan tagihan disalin ke clipboard!');
  }

  void _copyAccountNumber(UserProfile profile) {
    Clipboard.setData(ClipboardData(text: profile.accountNumber));
    UiFeedback.showSuccess(
      context,
      'Nomor rekening ${profile.bankName} (${profile.accountNumber}) disalin!',
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider).valueOrNull;
    final shares = _shares;
    final perPerson = _participants.isEmpty
        ? 0
        : (_grandTotal / _participants.length).round();
    final paidCount = _participants
        .where((participant) => participant.status == PaymentStatus.paid)
        .length;
    final unpaidCount = _participants.length - paidCount;
    final paidRatio =
        _participants.isEmpty ? 0.0 : paidCount / _participants.length;

    return Scaffold(
      appBar: AppBar(
        title: Text(_session.title),
        actions: [
          IconButton(
            key: const Key('detail-edit-button'),
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Ubah Sesi',
            onPressed: _editSession,
          ),
        ],
      ),
      body: SafeArea(
        child: AdaptiveContainer(
          maxWidth: 720,
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              Card(
                elevation: 2,
                color: Theme.of(context).colorScheme.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Semantics(
                    label:
                        'Total tagihan ${formatRupiah(_grandTotal)}, host ${_session.hostName}',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Total Tagihan',
                            style: Theme.of(context).textTheme.titleSmall),
                        const SizedBox(height: 4),
                        Text(
                          formatRupiah(_grandTotal),
                          key: const Key('session-detail-total-amount'),
                          style: Theme.of(context)
                              .textTheme
                              .headlineMedium
                              ?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onPrimaryContainer,
                              ),
                        ),
                        if (_items.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 12,
                            runSpacing: 4,
                            children: [
                              Text(
                                'Subtotal ${formatRupiah(_session.subtotalAmount)}',
                                style: const TextStyle(fontSize: 12),
                              ),
                              if (_session.taxBasisPoints > 0)
                                Text(
                                  'Pajak ${formatBasisPointsPercentage(_session.taxBasisPoints)} (${formatRupiah(_session.taxAmount)})',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              if (_session.serviceBasisPoints > 0)
                                Text(
                                  'Layanan ${formatBasisPointsPercentage(_session.serviceBasisPoints)} (${formatRupiah(_session.serviceAmount)})',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              if (_session.discountAmount > 0)
                                Text(
                                  'Diskon -${formatRupiah(_session.discountAmount)}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                            ],
                          ),
                        ],
                        const Divider(height: 24),
                        Wrap(
                          spacing: 12,
                          runSpacing: 6,
                          alignment: WrapAlignment.spaceBetween,
                          children: [
                            Text(
                              'Host: ${_session.hostName}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w500),
                            ),
                            Text(
                              'Rata-rata: ${formatRupiah(perPerson)} / orang',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (profile != null && profile.accountNumber.isNotEmpty) ...[
                const SizedBox(height: 12),
                Card(
                  elevation: 0,
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  child: ListTile(
                    leading: const CircleAvatar(
                      child: Icon(Icons.account_balance_outlined, size: 20),
                    ),
                    title: Text(
                      '${profile.bankName} • ${profile.accountNumber}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text('Rekening tujuan a.n. ${profile.name}'),
                    trailing: IconButton(
                      key: const Key('copy-account-button'),
                      tooltip: 'Salin nomor rekening',
                      icon: const Icon(Icons.copy_outlined, size: 20),
                      onPressed: () => _copyAccountNumber(profile),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: FilledButton.icon(
                        key: const Key('send-detail-notification-button'),
                        onPressed: () => _sendNotification(profile),
                        icon: const Icon(Icons.notifications_active),
                        label: const Text('Kirim Pengingat'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton.icon(
                        key: const Key('copy-summary-button'),
                        onPressed: () => _copySummary(profile),
                        icon: const Icon(Icons.copy),
                        label: const Text('Salin WA'),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Peserta Tagihan (${_participants.length})',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          'Lunas: $paidCount • Belum lunas: $unpaidCount',
                          key: const Key('payment-status-summary'),
                        ),
                      ],
                    ),
                  ),
                  if (_participants.isNotEmpty && unpaidCount > 0)
                    TextButton.icon(
                      key: const Key('mark-all-paid-button'),
                      onPressed: _isUpdatingPaymentStatus ? null : _markAllPaid,
                      icon: const Icon(Icons.done_all, size: 18),
                      label: const Text('Tandai Lunas'),
                    ),
                ],
              ),
              if (_participants.isNotEmpty) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: paidRatio,
                    minHeight: 6,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              if (_participants.isEmpty)
                const Card(
                  child: ListTile(
                    leading: Icon(Icons.group_add_outlined),
                    title: Text('Belum ada peserta'),
                    subtitle: Text(
                        'Tambahkan nama peserta saat membuat atau mengubah sesi.'),
                  ),
                )
              else
                ...shares.map(
                  (share) => _buildParticipantShareCard(context, share),
                ),
              const SizedBox(height: 20),
              Text('Item Pesanan (${_items.length})',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              if (_items.isEmpty)
                const Card(
                  child: ListTile(
                    leading: Icon(Icons.receipt_long_outlined),
                    title: Text('Belum ada rincian item pesanan'),
                    subtitle: Text(
                        'Tagihan dibagi rata antar peserta dari total keseluruhan.'),
                  ),
                )
              else
                ..._items.map(
                  (item) {
                    final consumerNames = _participants
                        .where((p) => item.allocatedParticipantIds.contains(p.id))
                        .map((p) => p.name)
                        .toList();
                    final consumerText = consumerNames.isEmpty
                        ? 'Dibagi semua peserta'
                        : 'Untuk: ${consumerNames.join(", ")}';
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        dense: true,
                        leading: const Icon(Icons.restaurant_menu),
                        title: Text(item.name,
                            style:
                                const TextStyle(fontWeight: FontWeight.w500)),
                        subtitle: Text(
                          '${item.quantity}x @ ${formatRupiah(item.price)} • $consumerText',
                        ),
                        trailing: Text(
                          formatRupiah(item.totalPrice),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    );
                  },
                ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildParticipantShareCard(BuildContext context, BillShare share) {
    final hasBreakdown = _items.isNotEmpty;
    final detailParts = <String>[
      if (hasBreakdown) 'Item ${formatRupiah(share.itemsSubtotal)}',
      if (share.taxShare > 0) 'Pajak ${formatRupiah(share.taxShare)}',
      if (share.serviceShare > 0) 'Layanan ${formatRupiah(share.serviceShare)}',
      if (share.discountShare > 0)
        'Diskon -${formatRupiah(share.discountShare)}',
    ];

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const CircleAvatar(
                  radius: 16,
                  child: Icon(Icons.person_outline, size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        share.participant.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        'Bagian: ${formatRupiah(share.amount)}',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                ActionChip(
                  key: Key('payment-status-${share.participant.id}'),
                  tooltip: 'Ketuk untuk mengubah status pembayaran',
                  label: Text(share.participant.status.name.toUpperCase()),
                  backgroundColor:
                      share.participant.status == PaymentStatus.paid
                          ? Colors.green.shade100
                          : Colors.orange.shade100,
                  onPressed: _isUpdatingPaymentStatus
                      ? null
                      : () => _togglePaymentStatus(share.participant),
                ),
              ],
            ),
            if (detailParts.isNotEmpty || share.allocatedItemNames.isNotEmpty) ...[
              const SizedBox(height: 6),
              if (detailParts.isNotEmpty)
                Text(
                  detailParts.join(' • '),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              if (share.allocatedItemNames.isNotEmpty)
                Text(
                  'Pesanan: ${share.allocatedItemNames.join(", ")}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Colors.grey.shade700,
                      ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
