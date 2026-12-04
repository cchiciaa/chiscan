import 'package:flutter_test/flutter_test.dart';
import 'package:chiscan_mobile/validators/bill_session_validator.dart';

void main() {
  test('validates tax and service percentages', () {
    expect(validateBillPercentage('11'), isNull);
    expect(validateBillPercentage('2,5'), isNull);
    expect(validateBillPercentage(''), isNotNull);
    expect(validateBillPercentage('NaN'), isNotNull);
    expect(validateBillPercentage('-1'), isNotNull);
    expect(validateBillPercentage('100.1'), isNotNull);
  });

  test('rejects discounts larger than the bill total', () {
    expect(validateBillDiscountAmount('0', maximum: 100000), isNull);
    expect(validateBillDiscountAmount('100000', maximum: 100000), isNull);
    expect(validateBillDiscountAmount('100001', maximum: 100000), isNotNull);
    expect(validateBillDiscountAmount('-1', maximum: 100000), isNotNull);
  });
}
