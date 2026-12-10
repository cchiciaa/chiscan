String formatRupiah(int amount, {bool withPrefix = true}) {
  final isNegative = amount < 0;
  final digits = amount.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final remaining = digits.length - i;
    if (i > 0 && remaining % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(digits[i]);
  }
  final formatted = '${isNegative ? '-' : ''}${buffer.toString()}';
  return withPrefix ? 'Rp $formatted' : formatted;
}

String formatBasisPointsPercentage(int basisPoints) {
  final value = basisPoints / 100;
  if (value == value.roundToDouble()) {
    return '${value.toInt()}%';
  }
  return '${value.toStringAsFixed(1).replaceAll('.', ',')}%';
}
