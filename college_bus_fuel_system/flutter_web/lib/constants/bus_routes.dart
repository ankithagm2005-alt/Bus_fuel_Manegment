class BusRouteItem {
  final String name;
  final String stops;

  const BusRouteItem({required this.name, required this.stops});
}

class BusRouteCatalog {
  static const String alurRouteName = 'GMIT – Alur Route';
  static const String alurRouteStops =
      'GMIT (Departure) → Alur Hatti → Alur → Mallapura → Kadajji → Putaknal → Bethur → Petrol Bunk → Basapura Cross → Ganesh Bhavan → Sulthan Gold Palace → GMIT (Arrival)';

  static const String budihalRouteName = 'GMIT – Budihal Route';
  static const String budihalRouteStops =
      'GMIT (Departure) → Budihal → Devarhatti → Kadlebalu → Amrutnagar → B Kalpanahalli → Bethur → Petrol Bunk → Basapura Cross → Ganesh Bhavan → Sulthan Gold Palace → GMIT (Arrival)';

  static const List<BusRouteItem> items = [
    BusRouteItem(name: alurRouteName, stops: alurRouteStops),
    BusRouteItem(name: budihalRouteName, stops: budihalRouteStops),
  ];

  static String? normalizeRoute(String? raw) {
    if (raw == null) return null;
    final t = raw.trim();
    if (t.isEmpty) return null;
    if (t == alurRouteName || t.contains('Alur')) return alurRouteName;
    if (t == budihalRouteName || t.contains('Budihal')) return budihalRouteName;
    return null;
  }

  static String? stopsFor(String? routeName) {
    final norm = normalizeRoute(routeName);
    if (norm == alurRouteName) return alurRouteStops;
    if (norm == budihalRouteName) return budihalRouteStops;
    return null;
  }
}
