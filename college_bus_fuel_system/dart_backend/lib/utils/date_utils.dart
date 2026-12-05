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

  /// Parses date from DB or string safely as UTC
  static DateTime? parseDate(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) {
      return value.isUtc
          ? value
          : DateTime.utc(value.year, value.month, value.day, value.hour, value.minute, value.second, value.millisecond);
    }
    final str = value.toString().trim();
    if (str.isEmpty || str == 'null') return null;
    try {
      final dt = DateTime.parse(str);
      final hasExplicitOffset = str.endsWith('Z') ||
          str.endsWith('z') ||
          str.contains('+') ||
          RegExp(r'-\d{2}:?\d{2}$').hasMatch(str);
      if (!dt.isUtc && !hasExplicitOffset) {
        return DateTime.utc(dt.year, dt.month, dt.day, dt.hour, dt.minute, dt.second, dt.millisecond);
      }
      return dt.toUtc();
    } catch (_) {
      try {
        return DateFormat('yyyy-MM-dd HH:mm:ss').parse(str, true);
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
