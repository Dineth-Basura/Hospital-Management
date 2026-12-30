import 'package:intl/intl.dart';

import '../config.dart';

class Fmt {
  Fmt._();

  static final _date = DateFormat('dd MMM yyyy');
  static final _dateTime = DateFormat('dd MMM yyyy, hh:mm a');
  static final _money = NumberFormat.currency(symbol: '${AppConfig.currency} ', decimalDigits: 2);
  static final _compact = NumberFormat.compact();

  static String date(DateTime? d) => d == null ? '-' : _date.format(d);

  /// "Fri 12 Dec" for short date buttons.
  static String dayShort(DateTime d) => DateFormat('EEE d MMM').format(d);

  static String dateTime(DateTime? d) => d == null ? '-' : _dateTime.format(d);

  static String money(num? v) => _money.format(v ?? 0);

  static String compact(num v) => _compact.format(v);

  /// 2500 -> "2,500"
  static String whole(num v) => NumberFormat.decimalPattern().format(v);

  /// "09:00" -> "9:00 AM"
  static String time(String hhmm) {
    final parts = hhmm.split(':');
    final dt = DateTime(2000, 1, 1, int.parse(parts[0]), int.parse(parts[1]));
    return DateFormat('h:mm a').format(dt);
  }

  /// Payment methods as staff and patients know them (ONLINE and PAYHERE are PayHere payments made in the portal).
  static String paymentMethod(String? v) => switch (v) {
        'ONLINE' || 'PAYHERE' => 'PayHere online',
        'BANK_SLIP' => 'Bank slip',
        _ => enumLabel(v),
      };

  /// Plain words for states whose technical name would not mean much to patients or staff.
  static const _plain = {
    'SCHEDULED': 'Confirmed',
    'PENDING_PAYMENT': 'Waiting for payment',
    'PENDING_DOCTOR_APPROVAL': 'Waiting for doctor',
    'PENDING_VERIFICATION': 'Waiting for approval',
    'REJECTED': 'Not accepted',
    'SUCCESS': 'Paid',
    'CANCELED': 'Not completed',
    'PENDING_APPROVAL': 'Waiting for approval',
  };

  /// "CHECKED_IN" -> "Checked in"
  static String enumLabel(String? v) {
    if (v == null || v.isEmpty) return '-';
    final plain = _plain[v];
    if (plain != null) return plain;
    final s = v.replaceAll('_', ' ').toLowerCase();
    return s[0].toUpperCase() + s.substring(1);
  }
}
