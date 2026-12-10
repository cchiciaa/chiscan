import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/bill_session.dart';
import '../providers/bill_session_provider.dart';
import '../utils/ui_feedback.dart';
import '../validators/bill_session_validator.dart';
import '../widgets/adaptive_container.dart';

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
  late final TextEditingController _itemNameController;
  late final TextEditingController _itemPriceController;
  late final TextEditingController _itemQuantityController;
  late final TextEditingController _taxController;
  late final TextEditingController _serviceController;
  late final TextEditingController _discountController;
  late List<BillItem> _items;
  bool _hasSubmitted = false;

  @override
  void initState() {
    super.initState();
    _titleController =
        TextEditingController(text: widget.sessionToEdit?.title ?? '');
    _hostController =
        TextEditingController(text: widget.sessionToEdit?.hostName ?? '');
    _participantsController = TextEditingController(
      text: widget.sessionToEdit?.participants
              .map((participant) => participant.name)
              .join(', ') ??
          '',
    );
    _itemNameController = TextEditingController();
    _itemPriceController = TextEditingController();
    _itemQuantityController = TextEditingController(text: '1');
    _taxController = TextEditingController(
      text: ((widget.sessionToEdit?.taxBasisPoints ?? 0) / 100).toString(),
    );
    _serviceController = TextEditingController(
      text: ((widget.sessionToEdit?.serviceBasisPoints ?? 0) / 100).toString(),
    );
    _discountController = TextEditingController(
      text: (widget.sessionToEdit?.discountAmount ?? 0).toString(),
    );
    _items = List<BillItem>.from(widget.sessionToEdit?.items ?? const []);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _hostController.dispose();
    _participantsController.dispose();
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
    return (percentage * 100).round();
  }

  int get _maximumDiscount {
    final subtotal = _items.fold<int>(0, (sum, item) => sum + item.totalPrice);
    return BillSession.computeGrandTotal(
      subtotal: subtotal,
      taxBasisPoints: _readBasisPoints(_taxController),
      serviceBasisPoints: _readBasisPoints(_serviceController),
    );
  }

  void _addItem() {
    final name = _itemNameController.text.trim();
    final price = int.tryParse(_itemPriceController.text.trim()) ?? 0;
    final quantity = int.tryParse(_itemQuantityController.text.trim()) ?? 0;
    if (name.isEmpty || price <= 0 || quantity <= 0) {
      UiFeedback.showError(
          context, 'Nama item, harga, dan jumlah harus valid.');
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
        ),
      ];
      _itemNameController.clear();
      _itemPriceController.clear();
      _itemQuantityController.text = '1';
    });
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final names = _participantsController.text
        .split(',')
        .map((name) => name.trim())
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList();
    final existingParticipants = {
      for (final participant
          in widget.sessionToEdit?.participants ?? const <BillParticipant>[])
        participant.name: participant,
    };
    if (!names.contains(_hostController.text.trim()) &&
        _hostController.text.trim().isNotEmpty) {
      names.insert(0, _hostController.text.trim());
    }
    final usedIds = <String>{
      for (final participant in existingParticipants.values) participant.id,
    };
    var nextGeneratedIndex = 0;
    String nextUniqueId() {
      while (usedIds.contains('p-$nextGeneratedIndex')) {
        nextGeneratedIndex++;
      }
      final generated = 'p-$nextGeneratedIndex';
      usedIds.add(generated);
      return generated;
    }

    final participants = List<BillParticipant>.generate(
      names.length,
      (index) {
        final existing = existingParticipants[names[index]];
        return BillParticipant(
          id: existing?.id ?? nextUniqueId(),
          name: names[index],
          status: existing?.status ?? PaymentStatus.pending,
        );
      },
    );
    setState(() => _hasSubmitted = true);
    final success = await ref.read(createSessionProvider.notifier).submit(
          title: _titleController.text,
          hostName: _hostController.text,
          id: widget.sessionToEdit?.id,
          participants: participants,
          items: _items,
          taxBasisPoints: _readBasisPoints(_taxController),
          serviceBasisPoints: _readBasisPoints(_serviceController),
          discountAmount: int.tryParse(_discountController.text.trim()) ?? 0,
        );
    if (success && mounted) {
      UiFeedback.showSuccess(
        context,
        widget.sessionToEdit != null
            ? 'Sesi "${_titleController.text}" berhasil diperbarui!'
            : 'Sesi "${_titleController.text}" berhasil dibuat!',
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final submitting = ref.watch(createSessionProvider).isLoading;
    final submitError = ref.watch(createSessionProvider).error;
    final isEditing = widget.sessionToEdit != null;

    return Scaffold(
      appBar: AppBar(
          title: Text(isEditing ? 'Ubah Sesi Tagihan' : 'Buat Sesi Baru')),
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
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                children: [
                  Semantics(
                    label: 'Input data dilakukan secara manual',
                    child: const Card(
                      child: ListTile(
                        leading: Icon(Icons.edit_outlined),
                        title: Text('Input manual'),
                        subtitle: Text(
                            'Scan kamera dan GPS belum diaktifkan; nama, peserta, dan item harus dimasukkan manual.'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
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
                  const SizedBox(height: 18),
                  TextFormField(
                    key: const Key('host-name-field'),
                    controller: _hostController,
                    scrollPadding: const EdgeInsets.only(bottom: 140),
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _submit(),
                    decoration: const InputDecoration(
                      labelText: 'Nama host',
                      hintText: 'Misal: Nadia, Budi, Ahmad',
                      helperText:
                          'Nama orang yang menalangi atau bertanggung jawab',
                      prefixIcon: Icon(Icons.person_outline),
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) => validateBillSession(
                            title: 'valid', hostName: value ?? '')
                        .hostNameError,
                  ),
                  const SizedBox(height: 18),
                  TextFormField(
                    key: const Key('session-participants-field'),
                    controller: _participantsController,
                    decoration: const InputDecoration(
                      labelText: 'Nama peserta (dipisahkan koma)',
                      hintText: 'Contoh: Ahmad, Siti, Budi',
                      prefixIcon: Icon(Icons.group_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text('Item Pesanan',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('item-name-field'),
                    controller: _itemNameController,
                    decoration: const InputDecoration(
                      labelText: 'Nama item',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('item-price-field'),
                          controller: _itemPriceController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Harga satuan',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 110,
                        child: TextField(
                          key: const Key('item-quantity-field'),
                          controller: _itemQuantityController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Jumlah',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const Key('add-item-button'),
                    onPressed: _addItem,
                    icon: const Icon(Icons.add),
                    label: const Text('Tambah Item'),
                  ),
                  if (_items.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    ..._items.map(
                      (item) => ListTile(
                        dense: true,
                        title: Text(item.name),
                        subtitle: Text('${item.quantity}x @ Rp ${item.price}'),
                        trailing: IconButton(
                          tooltip: 'Hapus item',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => setState(
                            () => _items = _items
                                .where((current) => current.id != item.id)
                                .toList(),
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  TextFormField(
                    key: const Key('session-tax-percentage-field'),
                    controller: _taxController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Pajak (%)',
                      hintText: 'Contoh: 11',
                      border: OutlineInputBorder(),
                    ),
                    validator: validateBillPercentage,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('session-service-percentage-field'),
                    controller: _serviceController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Biaya layanan (%)',
                      hintText: 'Contoh: 5',
                      border: OutlineInputBorder(),
                    ),
                    validator: validateBillPercentage,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('session-discount-amount-field'),
                    controller: _discountController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Diskon (Rp)',
                      hintText: 'Contoh: 10000',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) => validateBillDiscountAmount(
                      value,
                      maximum: _maximumDiscount,
                    ),
                  ),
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
                              isEditing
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
            ),
          ),
        ),
      ),
    );
  }
}
