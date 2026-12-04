class BillSessionValidation {
  const BillSessionValidation({this.titleError, this.hostNameError});

  final String? titleError;
  final String? hostNameError;

  bool get isValid => titleError == null && hostNameError == null;
}

BillSessionValidation validateBillSession({required String title, required String hostName}) {
  return BillSessionValidation(
    titleError: title.trim().isEmpty ? 'Nama sesi wajib diisi.' : null,
    hostNameError: hostName.trim().isEmpty ? 'Nama host wajib diisi.' : null,
  );
}

String? validateBillPercentage(String? value) {
  final normalized = (value ?? '').trim().replaceAll(',', '.');
  final percentage = double.tryParse(normalized);
  if (percentage == null || !percentage.isFinite || percentage < 0 || percentage > 100) {
    return 'Persentase harus berupa angka antara 0 dan 100.';
  }
  return null;
}

String? validateBillDiscountAmount(String? value, {required int maximum}) {
  final amount = int.tryParse((value ?? '').trim());
  if (amount == null || amount < 0) {
    return 'Diskon harus berupa nominal Rupiah yang valid.';
  }
  if (amount > maximum) {
    return 'Diskon tidak boleh melebihi total tagihan.';
  }
  return null;
}
