import 'package:intl/intl.dart';

class IstDateUtils {
  // IST is UTC + 5 hours 30 minutes
  static const Duration istOffset = Duration(hours: 5, minutes: 30);

  /// Current UTC DateTime
  static DateTime nowUtc() => DateTime.now().toUtc();

  /// Current IST DateTime
  static DateTime nowIst() => nowUtc().add(istOffset);

  /// Converts a UTC DateTime to IST
  static DateTime toIst(DateTime? dt) {
    if (dt == null) return nowIst();
    final utc = dt.isUtc ? dt : dt.toUtc();
    return utc.add(istOffset);
  }

  /// Parses date from DB or string safely
  static DateTime? parseDate(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    final str = value.toString().trim();
    if (str.isEmpty || str == 'null') return null;
    try {
      return DateTime.parse(str);
    } catch (_) {
      try {
        return DateFormat('yyyy-MM-dd HH:mm:ss').parse(str);
      } catch (_) {
        return null;
      }
    }
  }

  /// Returns ISO 8601 UTC string (e.g., 2026-11-25T06:24:47Z)
  static String? formatIsoUtc(dynamic dt) {
    final parsed = parseDate(dt);
    if (parsed == null) return null;
    final utc = parsed.isUtc ? parsed : parsed.toUtc();
    return '${utc.toIso8601String().split('.').first}Z';
  }

  /// Returns IST formatted as "DD-MM-YYYY HH:mm:ss"
  static String? formatIstDateTime(dynamic dt) {
    final parsed = parseDate(dt);
    if (parsed == null) return null;
    final ist = toIst(parsed);
    return DateFormat('dd-MM-yyyy HH:mm:ss').format(ist);
  }

  /// Returns IST formatted as "DD-MM-YYYY"
  static String? formatIstDate(dynamic dt) {
    final parsed = parseDate(dt);
    if (parsed == null) return null;
    final ist = toIst(parsed);
    return DateFormat('dd-MM-yyyy').format(ist);
  }

  /// Returns IST formatted as "hh:mm:ss a" or "hh:mm a"
  static String? formatIstTime(dynamic dt, {bool withSeconds = false}) {
    final parsed = parseDate(dt);
    if (parsed == null) return null;
    final ist = toIst(parsed);
    return DateFormat(withSeconds ? 'hh:mm:ss a' : 'hh:mm a').format(ist);
  }
}
