import 'package:intl/intl.dart';

class IstFormatter {
  static final NumberFormat _inNum = NumberFormat.decimalPattern('en_IN');

  static String formatInr(num? val, {int decimals = 0}) {
    final v = (val ?? 0).toDouble();
    if (decimals == 0) {
      return '₹${_inNum.format(v.round())}';
    }
    final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: decimals);
    return fmt.format(v);
  }

  static String formatNumber(num? val, {int decimals = 1}) {
    final v = (val ?? 0).toDouble();
    if (decimals == 0) return _inNum.format(v.round());
    final fmt = NumberFormat('#,##,##0.${'0' * decimals}', 'en_IN');
    return fmt.format(v);
  }

  static DateTime? _parseToIst(dynamic input) {
    if (input == null) return null;
    final raw = input.toString().trim();
    if (raw.isEmpty) return null;
    try {
      DateTime dt = DateTime.parse(raw);
      if (!dt.isUtc && !raw.endsWith('Z') && !raw.contains('+')) {
        dt = DateTime.utc(dt.year, dt.month, dt.day, dt.hour, dt.minute, dt.second, dt.millisecond);
      } else {
        dt = dt.toUtc();
      }
      return dt.add(const Duration(hours: 5, minutes: 30));
    } catch (_) {
      return null;
    }
  }

  static String formatDateIST(dynamic input) {
    final ist = _parseToIst(input);
    if (ist == null) return input?.toString() ?? '—';
    return DateFormat('dd MMM yyyy').format(ist);
  }

  static String formatTimeIST(dynamic input) {
    final ist = _parseToIst(input);
    if (ist == null) return '';
    return '${DateFormat('hh:mm a').format(ist)} IST';
  }

  static String formatDateTimeIST(dynamic input) {
    final ist = _parseToIst(input);
    if (ist == null) return input?.toString() ?? '—';
    return '${DateFormat('dd MMM yyyy, hh:mm a').format(ist)} IST';
  }

  static String currentIstDateTime() {
    final ist = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    return '${DateFormat('dd MMM yyyy, hh:mm a').format(ist)} IST';
  }
}
