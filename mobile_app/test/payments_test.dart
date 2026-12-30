import 'package:flutter_test/flutter_test.dart';
import 'package:hms_mobile/core/utils/formatters.dart';
import 'package:hms_mobile/models/models.dart';

void main() {
  test('online payment reads the server response', () {
    final p = OnlinePayment({
      'id': 7, 'orderId': 'HMSABC', 'purpose': 'LAB', 'description': 'Lab report: CBC', 'amount': 1500,
      'currency': 'LKR', 'status': 'PENDING', 'labTestIds': [3, 4], 'checkoutUrl': '/pay/TOKEN', 'simulateAvailable': false,
    });
    expect(p.isAppointment, isFalse);
    expect(p.pending, isTrue);
    expect(p.paid, isFalse);
    expect(p.amount, 1500.0);
    expect(p.labTestIds, [3, 4]);
    expect(p.checkoutUrl, '/pay/TOKEN');
  });

  test('locked lab test exposes its lock state and no result', () {
    final t = LabTest({'id': 1, 'status': 'COMPLETED', 'reportLocked': true, 'paidOnline': false, 'billed': false, 'price': 900});
    expect(t.reportLocked, isTrue);
    expect(t.billed, isFalse);
    expect(t.resultValue, isNull);
  });

  test('online payments are labelled as PayHere for staff', () {
    expect(Fmt.paymentMethod('ONLINE'), 'PayHere online');
    expect(Fmt.paymentMethod('CASH'), Fmt.enumLabel('CASH'));
  });
}
