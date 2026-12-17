import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/auth_models.dart';
import '../models/bill_session.dart';
import '../providers/bill_session_provider.dart';
import '../providers/profile_provider.dart';
import '../utils/currency_formatter.dart';
import '../utils/ui_feedback.dart';
import '../validators/bill_session_validator.dart';
import '../widgets/adaptive_container.dart';

enum _DiscountMode { nominal, percentage }

class CreateSessionScreen extends ConsumerStatefulWidget {
  const CreateSessionScreen({super.key, this.sessionToEdit});

  final BillSession? sessionToEdit;

  @override
  ConsumerState<CreateSessionScreen> createState() =>
      _CreateSessionScreenState();
}

class _CreateSessionScreenState extends ConsumerState<CreateSessionScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _hostController;
  late final TextEditingController _participantsController;
  late final TextEditingController _quickTotalController;
  late final TextEditingController _itemNameController;
  late final TextEditingController _itemPriceController;
  late final TextEditingController _itemQuantityController;
  late final TextEditingController _taxController;
  late final TextEditingController _serviceController;
  late final TextEditingController _discountController;
  late List<BillItem> _items;
  late final Map<String, BillParticipant> _participantLookup;
  _DiscountMode _discountMode = _DiscountMode.nominal;
  List<String> _draftItemAllocatedIds = [];
  bool _hasSubmitted = false;
  int _nextGeneratedId = 0;

  @override
  void initState() {
    super.initState();
    final editSession = widget.sessionToEdit;
    _titleController = TextEditingController(text: editSession?.title ?? '');
    _hostController = TextEditingController(text: editSession?.hostName ?? '');
    _participantsController = TextEditingController(
      text: editSession?.participants
              .map((participant) => participant.name)
              .join(', ') ??
          '',
    );
    _quickTotalController = TextEditingController(
      text: editSession != null &&
              editSession.items.isEmpty &&
              editSession.grandTotalAmount > 0
          ? editSession.grandTotalAmount.toString()
          : '',
    );
    _itemNameController = TextEditingController();
    _itemPriceController = TextEditingController();
    _itemQuantityController = TextEditingController(text: '1');
    _taxController = TextEditingController(
      text: _formatControllerPercentage(editSession?.taxBasisPoints ?? 0),
    );
    _serviceController = TextEditingController(
      text: _formatControllerPercentage(editSession?.serviceBasisPoints ?? 0),
    );
    _discountController = TextEditingController(
      text: (editSession?.discountAmount ?? 0).toString(),
    );
    _items = List<BillItem>.from(editSession?.items ?? const []);
    _participantLookup = {
      for (final participant in editSession?.participants ?? const <BillParticipant>[])
        participant.name: participant,
    };

    for (final controller in [
      _hostController,
      _participantsController,
      _quickTotalController,
      _taxController,
      _serviceController,
      _discountController,
    ]) {
      controller.addListener(_onFormValuesChanged);
    }
  }

  String _formatControllerPercentage(int basisPoints) {
    final value = basisPoints / 100;
    return value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toString();
  }

  void _onFormValuesChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final controller in [
      _hostController,
      _participantsController,
      _quickTotalController,
      _taxController,
      _serviceController,
      _discountController,
    ]) {
      controller.removeListener(_onFormValuesChanged);
    }
    _titleController.dispose();
    _hostController.dispose();
    _participantsController.dispose();
    _quickTotalController.dispose();
    _itemNameController.dispose();
    _itemPriceController.dispose();
    _itemQuantityController.dispose();
    _taxController.dispose();
    _serviceController.dispose();
    _discountController.dispose();
    super.dispose();
  }

  int _readBasisPoints(TextEditingController controller) {
    final percentage =
        double.tryParse(controller.text.trim().replaceAll(',', '.')) ?? 0;
    if (!percentage.isFinite || percentage < 0) return 0;
    return (percentage * 100).round();
  }

  int get _subtotal => _items.fold<int>(0, (sum, item) => sum + item.totalPrice);

  int get _taxBasisPoints => _readBasisPoints(_taxController);
  int get _serviceBasisPoints => _readBasisPoints(_serviceController);

  int get _taxAmount => _subtotal * _taxBasisPoints ~/ 10000;
  int get _serviceAmount => _subtotal * _serviceBasisPoints ~/ 10000;

  int get _maximumDiscount => _subtotal + _taxAmount + _serviceAmount;

  int get _resolvedDiscountAmount {
    if (_items.isEmpty) return 0;
    if (_discountMode == _DiscountMode.nominal) {
      return int.tryParse(_discountController.text.trim()) ?? 0;
    }
    final basisPoints = _readBasisPoints(_discountController);
    final raw = _subtotal * basisPoints ~/ 10000;
    return raw > _maximumDiscount ? _maximumDiscount : raw;
  }

  int get _liveGrandTotal {
    if (_items.isEmpty) {
      return int.tryParse(_quickTotalController.text.trim()) ?? 0;
    }
    return BillSession.computeGrandTotal(
      subtotal: _subtotal,
      taxBasisPoints: _taxBasisPoints,
      serviceBasisPoints: _serviceBasisPoints,
      discountAmount: _resolvedDiscountAmount,
    );
  }

  List<BillParticipant> _resolveParticipants() {
    final names = _participantsController.text
        .split(',')
        .map((name) => name.trim())
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList();
    final hostName = _hostController.text.trim();
    if (hostName.isNotEmpty && !names.contains(hostName)) {
      names.insert(0, hostName);
    }

    final usedIds = <String>{
      for (final participant in _participantLookup.values) participant.id,
    };
    String nextUniqueId() {
      while (usedIds.contains('p-$_nextGeneratedId')) {
        _nextGeneratedId++;
      }
      final generated = 'p-$_nextGeneratedId';
      usedIds.add(generated);
      return generated;
    }

    return names.map((name) {
      final existing = _participantLookup[name];
      if (existing != null) return existing;
      final created = BillParticipant(
        id: nextUniqueId(),
        name: name,
        status: name == hostName ? PaymentStatus.paid : PaymentStatus.pending,
      );
      _participantLookup[name] = created;
      return created;
    }).toList();
  }

  void _removeParticipant(String name) {
    final currentNames = _participantsController.text
        .split(',')
        .map((entry) => entry.trim())
        .where((entry) => entry.isNotEmpty && entry != name)
        .toList();
    _participantsController.text = currentNames.join(', ');
    final removedId = _participantLookup[name]?.id;
    if (removedId != null) {
      setState(() {
        _draftItemAllocatedIds = _draftItemAllocatedIds
            .where((id) => id != removedId)
            .toList();
        _items = _items
            .map(
              (item) => item.copyWith(
                allocatedParticipantIds: item.allocatedParticipantIds
                    .where((id) => id != removedId)
                    .toList(),
              ),
            )
            .toList();
      });
    }
  }

  void _toggleDraftAllocation(String participantId) {
    setState(() {
      if (_draftItemAllocatedIds.contains(participantId)) {
        _draftItemAllocatedIds = _draftItemAllocatedIds
            .where((id) => id != participantId)
            .toList();
      } else {
        _draftItemAllocatedIds = [..._draftItemAllocatedIds, participantId];
      }
    });
  }

  void _toggleItemAllocation(String itemId, String participantId) {
    setState(() {
      _items = _items.map((item) {
        if (item.id != itemId) return item;
        final current = item.allocatedParticipantIds;
        final next = current.contains(participantId)
            ? current.where((id) => id != participantId).toList()
            : [...current, participantId];
        return item.copyWith(allocatedParticipantIds: next);
      }).toList();
    });
  }

  void _clearItemAllocation(String itemId) {
    setState(() {
      _items = _items
          .map((item) => item.id == itemId
              ? item.copyWith(allocatedParticipantIds: const [])
              : item)
          .toList();
    });
  }

  void _addItem() {
    final name = _itemNameController.text.trim();
    final price = int.tryParse(_itemPriceController.text.trim()) ?? 0;
    final quantity = int.tryParse(_itemQuantityController.text.trim()) ?? 0;
    if (name.isEmpty || price <= 0 || quantity <= 0) {
      UiFeedback.showError(
          context, 'Nama item, harga, dan jumlah harus lebih dari 0.');
      return;
    }
    setState(() {
      _items = [
        ..._items,
        BillItem(
          id: 'item-${DateTime.now().microsecondsSinceEpoch}',
          name: name,
          price: price,
          quantity: quantity,
          allocatedParticipantIds: List<String>.from(_draftItemAllocatedIds),
        ),
      ];
      _itemNameController.clear();
      _itemPriceController.clear();
      _itemQuantityController.text = '1';
      _draftItemAllocatedIds = [];
    });
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final participants = _resolveParticipants();
    final validIds = participants.map((participant) => participant.id).toSet();
    final cleanedItems = _items
        .map(
          (item) => item.copyWith(
            allocatedParticipantIds: item.allocatedParticipantIds
                .where(validIds.contains)
                .toList(),
          ),
        )
        .toList();
    final quickTotal = cleanedItems.isEmpty
        ? (int.tryParse(_quickTotalController.text.trim()) ?? 0)
        : null;

    setState(() => _hasSubmitted = true);
    final success = await ref.read(createSessionProvider.notifier).submit(
          title: _titleController.text,
          hostName: _hostController.text,
          id: widget.sessionToEdit?.id,
          participants: participants,
          items: cleanedItems,
          taxBasisPoints: _taxBasisPoints,
          serviceBasisPoints: _serviceBasisPoints,
          discountAmount: _resolvedDiscountAmount,
          grandTotalAmount: quickTotal,
        );
    if (success && mounted) {
      UiFeedback.showSuccess(
        context,
        widget.sessionToEdit != null
            ? 'Sesi "${_titleController.text.trim()}" berhasil diperbarui!'
            : 'Sesi "${_titleController.text.trim()}" berhasil dibuat!',
      );
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final submitting = ref.watch(createSessionProvider).isLoading;
    final submitError = ref.watch(createSessionProvider).error;
    final profileName = ref.watch(profileProvider).valueOrNull?.name;
    final isEditing = widget.sessionToEdit != null;
    final participants = _resolveParticipants();

    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Ubah Sesi Tagihan' : 'Buat Sesi Baru'),
      ),
      body: SafeArea(
        child: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          behavior: HitTestBehavior.opaque,
          child: AdaptiveContainer(
            maxWidth: 640,
            child: Form(
              key: _formKey,
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  Text(
                    'Info Sesi & Pembayar Utama',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('session-title-field'),
                    controller: _titleController,
                    scrollPadding: const EdgeInsets.only(bottom: 140),
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Nama tempat atau event',
                      hintText: 'Misal: Kopi Kenangan, Sederhana Bintaro',
                      helperText: 'Wajib diisi sebagai judul sesi tagihan',
                      prefixIcon: Icon(Icons.place_outlined),
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) => validateBillSession(
                            title: value ?? '', hostName: 'valid')
                        .titleError,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    key: const Key('host-name-field'),
                    controller: _hostController,
                    scrollPadding: const EdgeInsets.only(bottom: 140),
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Nama host',
                      hintText: 'Misal: Nadia, Budi, Ahmad',
                      helperText: 'Orang yang menalangi pembayaran tagihan',
                      prefixIcon: Icon(Icons.person_outline),
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) => validateBillSession(
                            title: 'valid', hostName: value ?? '')
                        .hostNameError,
                  ),
                  if (profileName != null &&
                      profileName.isNotEmpty &&
                      _hostController.text.trim() != profileName) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ActionChip(
                        key: const Key('use-profile-host-chip'),
                        avatar: const Icon(Icons.person_pin_outlined, size: 18),
                        label: Text('Gunakan nama profil ($profileName)'),
                        onPressed: () => _hostController.text = profileName,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  TextFormField(
                    key: const Key('session-participants-field'),
                    controller: _participantsController,
                    scrollPadding: const EdgeInsets.only(bottom: 140),
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Daftar peserta',
                      hintText: 'Contoh: Ahmad, Siti, Budi',
                      helperText: 'Pisahkan nama dengan koma; host otomatis masuk',
                      prefixIcon: Icon(Icons.group_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (participants.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: participants.map((participant) {
                        final isHost =
                            participant.name == _hostController.text.trim();
                        return InputChip(
                          avatar: Icon(
                            isHost ? Icons.star_outline : Icons.person_outline,
                            size: 16,
                          ),
                          label: Text(
                            isHost
                                ? '${participant.name} (Host)'
                                : participant.name,
                          ),
                          onDeleted: isHost
                              ? null
                              : () => _removeParticipant(participant.name),
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Item Pesanan (${_items.length})',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                      ),
                      if (_items.isNotEmpty)
                        Text(
                          'Subtotal: ${formatRupiah(_subtotal)}',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Card(
                    elevation: 0,
                    color: Theme.of(context).colorScheme.surfaceContainerLow,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            key: const Key('item-name-field'),
                            controller: _itemNameController,
                            scrollPadding: const EdgeInsets.only(bottom: 140),
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              labelText: 'Nama item',
                              hintText: 'Misal: Nasi Goreng, Pizza Sharing',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  key: const Key('item-price-field'),
                                  controller: _itemPriceController,
                                  scrollPadding:
                                      const EdgeInsets.only(bottom: 140),
                                  textInputAction: TextInputAction.next,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Harga satuan',
                                    prefixText: 'Rp ',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 100,
                                child: TextField(
                                  key: const Key('item-quantity-field'),
                                  controller: _itemQuantityController,
                                  scrollPadding:
                                      const EdgeInsets.only(bottom: 140),
                                  textInputAction: TextInputAction.done,
                                  onSubmitted: (_) => _addItem(),
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Jumlah',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (participants.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              'Konsumen item ini (kosongkan = dibagi semua):',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: participants.map((participant) {
                                final selected = _draftItemAllocatedIds
                                    .contains(participant.id);
                                return FilterChip(
                                  key: Key('draft-participant-${participant.id}'),
                                  label: Text(participant.name),
                                  selected: selected,
                                  onSelected: (_) =>
                                      _toggleDraftAllocation(participant.id),
                                );
                              }).toList(),
                            ),
                          ],
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            key: const Key('add-item-button'),
                            onPressed: _addItem,
                            icon: const Icon(Icons.add),
                            label: const Text('Tambah Item'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_items.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    ..._items.map(
                      (item) => _buildItemCard(context, item, participants),
                    ),
                  ] else ...[
                    const SizedBox(height: 14),
                    TextFormField(
                      key: const Key('quick-total-field'),
                      controller: _quickTotalController,
                      scrollPadding: const EdgeInsets.only(bottom: 140),
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Total tagihan langsung (opsional)',
                        hintText: 'Isi jika ingin bagi rata tanpa rincian item',
                        prefixText: 'Rp ',
                        prefixIcon: Icon(Icons.calculate_outlined),
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        final text = (value ?? '').trim();
                        if (text.isEmpty) return null;
                        final parsed = int.tryParse(text);
                        if (parsed == null || parsed < 0) {
                          return 'Total tagihan harus berupa angka Rupiah yang valid.';
                        }
                        return null;
                      },
                    ),
                  ],
                  const SizedBox(height: 24),
                  Text(
                    'Pajak, Biaya Layanan, & Diskon',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    key: const Key('session-tax-percentage-field'),
                    controller: _taxController,
                    scrollPadding: const EdgeInsets.only(bottom: 140),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Pajak (%)',
                      hintText: 'Contoh: 11',
                      prefixIcon: Icon(Icons.percent),
                      border: OutlineInputBorder(),
                    ),
                    validator: validateBillPercentage,
                  ),
                  const SizedBox(height: 8),
                  _buildPercentagePresets(
                    values: const ['0', '10', '11'],
                    controller: _taxController,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('session-service-percentage-field'),
                    controller: _serviceController,
                    scrollPadding: const EdgeInsets.only(bottom: 140),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Biaya layanan (%)',
                      hintText: 'Contoh: 5',
                      prefixIcon: Icon(Icons.room_service_outlined),
                      border: OutlineInputBorder(),
                    ),
                    validator: validateBillPercentage,
                  ),
                  const SizedBox(height: 8),
                  _buildPercentagePresets(
                    values: const ['0', '5', '10'],
                    controller: _serviceController,
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        key: const Key('discount-mode-nominal'),
                        label: const Text('Diskon Nominal (Rp)'),
                        selected: _discountMode == _DiscountMode.nominal,
                        onSelected: (_) {
                          setState(() {
                            _discountMode = _DiscountMode.nominal;
                            _discountController.text = '0';
                          });
                        },
                      ),
                      ChoiceChip(
                        key: const Key('discount-mode-percentage'),
                        label: const Text('Diskon Persen (%)'),
                        selected: _discountMode == _DiscountMode.percentage,
                        onSelected: (_) {
                          setState(() {
                            _discountMode = _DiscountMode.percentage;
                            _discountController.text = '0';
                          });
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    key: const Key('session-discount-amount-field'),
                    controller: _discountController,
                    scrollPadding: const EdgeInsets.only(bottom: 140),
                    keyboardType: _discountMode == _DiscountMode.percentage
                        ? const TextInputType.numberWithOptions(decimal: true)
                        : TextInputType.number,
                    decoration: InputDecoration(
                      labelText: _discountMode == _DiscountMode.percentage
                          ? 'Diskon (%)'
                          : 'Diskon (Rp)',
                      hintText: _discountMode == _DiscountMode.percentage
                          ? 'Contoh: 15'
                          : 'Contoh: 10000',
                      prefixText:
                          _discountMode == _DiscountMode.nominal ? 'Rp ' : null,
                      helperText: _discountMode == _DiscountMode.percentage &&
                              _items.isNotEmpty
                          ? 'Potongan setara ${formatRupiah(_resolvedDiscountAmount)}'
                          : null,
                      border: const OutlineInputBorder(),
                    ),
                    validator: (value) => _discountMode ==
                            _DiscountMode.percentage
                        ? validateBillPercentage(value)
                        : validateBillDiscountAmount(
                            value,
                            maximum: _maximumDiscount,
                          ),
                  ),
                  const SizedBox(height: 20),
                  _buildLiveSummaryCard(context, participants.length),
                  const SizedBox(height: 18),
                  Semantics(
                    button: true,
                    label: isEditing
                        ? 'Perbarui sesi tagihan'
                        : 'Simpan sesi tagihan',
                    child: SizedBox(
                      height: 48,
                      child: FilledButton(
                        key: const Key('create-session-button'),
                        onPressed: submitting ? null : _submit,
                        child: submitting
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white),
                              )
                            : Text(isEditing ? 'Perbarui Sesi' : 'Simpan Sesi'),
                      ),
                    ),
                  ),
                  if (_hasSubmitted && submitError != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.error_outline,
                              color: Theme.of(context).colorScheme.error,
                              size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              submitError is AuthException
                                  ? submitError.message
                                  : isEditing
                                      ? 'Sesi gagal diperbarui. Coba lagi.'
                                      : 'Sesi gagal dibuat. Coba lagi.',
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onErrorContainer,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (submitting) ...[
                    const SizedBox(height: 12),
                    const Center(
                      child: Text(
                        'Menyimpan data sesi, mohon tunggu...',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ),
                  ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPercentagePresets({
    required List<String> values,
    required TextEditingController controller,
  }) {
    return Wrap(
      spacing: 8,
      children: values
          .map(
            (value) => ActionChip(
              label: Text('$value%'),
              onPressed: () => controller.text = value,
            ),
          )
          .toList(),
    );
  }

  Widget _buildItemCard(
    BuildContext context,
    BillItem item,
    List<BillParticipant> participants,
  ) {
    final allocatedParticipants = participants
        .where((participant) => item.allocatedParticipantIds.contains(participant.id))
        .toList();
    final allocationLabel = allocatedParticipants.isEmpty
        ? 'Dibagi rata (${participants.isEmpty ? "semua" : "${participants.length} org"})'
        : allocatedParticipants.length == 1
            ? 'Pribadi: ${allocatedParticipants.first.name}'
            : 'Patungan: ${allocatedParticipants.map((p) => p.name).join(", ")}';

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${item.quantity}x @ ${formatRupiah(item.price)} = ${formatRupiah(item.totalPrice)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Hapus item',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(
                    () => _items = _items
                        .where((current) => current.id != item.id)
                        .toList(),
                  ),
                ),
              ],
            ),
            Text(
              allocationLabel,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (participants.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  FilterChip(
                    label: const Text('Semua'),
                    selected: allocatedParticipants.isEmpty,
                    onSelected: (_) => _clearItemAllocation(item.id),
                  ),
                  ...participants.map((participant) {
                    final selected =
                        item.allocatedParticipantIds.contains(participant.id);
                    return FilterChip(
                      label: Text(participant.name),
                      selected: selected,
                      onSelected: (_) =>
                          _toggleItemAllocation(item.id, participant.id),
                    );
                  }),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLiveSummaryCard(BuildContext context, int participantCount) {
    final perPerson =
        participantCount > 0 ? (_liveGrandTotal / participantCount).round() : 0;

    return Card(
      color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.5),
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Ringkasan Perhitungan',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            if (_items.isNotEmpty) ...[
              _summaryRow('Subtotal Item', formatRupiah(_subtotal)),
              _summaryRow(
                'Pajak (${formatBasisPointsPercentage(_taxBasisPoints)})',
                formatRupiah(_taxAmount),
              ),
              _summaryRow(
                'Layanan (${formatBasisPointsPercentage(_serviceBasisPoints)})',
                formatRupiah(_serviceAmount),
              ),
              _summaryRow(
                'Diskon',
                '- ${formatRupiah(_resolvedDiscountAmount)}',
              ),
              const Divider(height: 16),
            ],
            _summaryRow(
              'Total Tagihan',
              formatRupiah(_liveGrandTotal),
              isBold: true,
            ),
            if (participantCount > 0) ...[
              const SizedBox(height: 4),
              _summaryRow(
                'Peserta ($participantCount org)',
                _items.isEmpty
                    ? '${formatRupiah(perPerson)} / orang'
                    : 'Rata-rata ${formatRupiah(perPerson)} / orang',
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _summaryRow(String label, String value, {bool isBold = false}) {
    final style = isBold
        ? const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)
        : const TextStyle(fontSize: 13);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(label, style: style)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(value, style: style, textAlign: TextAlign.end),
          ),
        ],
      ),
    );
  }
}
