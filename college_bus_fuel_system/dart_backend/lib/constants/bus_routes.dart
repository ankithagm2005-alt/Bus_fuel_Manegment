/// Canonical institutional bus routes configured for Fleet Management & Audit Trail.
class BusRouteCatalog {
  static const String alurRouteName = 'GMIT – Alur Route';
  static const String alurRouteStops =
      'GMIT (Departure) → Alur Hatti → Alur → Mallapura → Kadajji → Putaknal → Bethur → Petrol Bunk → Basapura Cross → Ganesh Bhavan → Sulthan Gold Palace → GMIT (Arrival)';

  static const String budihalRouteName = 'GMIT – Budihal Route';
  static const String budihalRouteStops =
      'GMIT (Departure) → Budihal → Devarhatti → Kadlebalu → Amrutnagar → B Kalpanahalli → Bethur → Petrol Bunk → Basapura Cross → Ganesh Bhavan → Sulthan Gold Palace → GMIT (Arrival)';

  static const Map<String, String> routes = {
    alurRouteName: alurRouteStops,
    budihalRouteName: budihalRouteStops,
  };

  static String? normalizeRoute(String? raw) {
    if (raw == null) return null;
    final t = raw.trim();
    if (t.isEmpty) return null;
    if (routes.containsKey(t)) return t;
    if (t.contains('Alur')) return alurRouteName;
    if (t.contains('Budihal')) return budihalRouteName;
    return null;
  }

  static String? stopsFor(String? routeName) {
    final norm = normalizeRoute(routeName);
    return norm != null ? routes[norm] : null;
  }
}
