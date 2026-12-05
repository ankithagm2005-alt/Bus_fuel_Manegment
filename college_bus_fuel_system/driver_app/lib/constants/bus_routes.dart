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

  static const String belludiRouteName = 'GMIT – Belludi Route';
  static const String belludiRouteStops =
      'GMIT (Departure) → Belludi → Bypass → Vidyanagar Petrol Bunk → Srikanth Talkies → Shivamogga Circle → Harapanahalli Circle → KSRTC Bus Stand → Reliance Petrol Bunk → Railway Gate → Doddabathi → GMIT (Arrival)';

  static const String gutturRouteName = 'GMIT – Guttur Route';
  static const String gutturRouteStops =
      'GMIT (Departure) → Guttur → St. Johns School → Mysore Kirloskar Ltd. → A.K. Colony → Harapanahalli Circle → KSRTC Bus Stand → Reliance Petrol Bunk → Railway Gate → Amaravathi → Court → Doddabathi → GMIT (Arrival)';

  static const String kumarapatnamRouteName = 'GMIT – Kumarapatnam Route';
  static const String kumarapatnamRouteStops =
      'GMIT (Departure) → Kumarapatnam → Raghavendra Temple → Harapanahalli Circle → KSRTC Bus Stand → Reliance Petrol Bunk → Railway Gate → Doddabathi → GMIT (Arrival)';

  static const String basapurRouteName = 'GMIT – Basapur Route';
  static const String basapurRouteStops =
      'GMIT (Departure) → Anjaneya Temple → SBI ATM → Ninchana School → Society → KSS College → Durgambika School → Chikkamani Badavane → GMIT (Arrival)';

  static const String bhagirathiRamanagaraRouteName = 'GMIT – Bhagirathi Circle / Ramanagara Route';
  static const String bhagirathiRamanagaraRouteStops =
      'GMIT (Departure) – 7:00 AM → Bhagirathi Circle – 7:17 AM → Kalidasa Circle – 7:20 AM → D R Circle – 7:22 AM → Saibaba Temple – 7:23 AM → SS Hospital – 7:25 AM → Ramanagara – 7:30 AM → GMIT (Arrival) – 7:50 AM';

  static const String nittuvalliVidyanagarRouteName = 'GMIT – Nittuvalli / Vidyanagar Route';
  static const String nittuvalliVidyanagarRouteStops =
      'GMIT (Departure) → Stadium → Nittuvalli Circle → Govt. ITI College → More Shop → Vani Ricemill → Syndicate Bank → Ganesha Temple → Vidyanagar 6th Bus Stop → Vidyanagar 5th Bus Stop → Anjaneya Temple → Eshwara Temple → Vidyanagar 2nd Bus Stop → Vidyanagar 1st Bus Stop → Nuthan College → SRP School → GMIT (Arrival)';

  static const String avaragereRouteName = 'GMIT – Avaragere Route';
  static const String avaragereRouteStops =
      'GMIT (Departure) → Ganesha Temple → Avaragere → DCM → KSRTC Bus Stand → Sulthan Gold Palace → Ahaar 2000 → High School Field → Aruna Talkies → Vinobhanagar → Pooja Hotel → LIC Office Branch 2 → GMIT (Arrival)';

  static const String shamanurSsLayoutRouteName = 'GMIT – Shamanur / SS Layout Route';
  static const String shamanurSsLayoutRouteStops =
      'GMIT (Departure) → Water Tank → Roti Ghar → Venkateshwara Temple → Boys Hostel Road → Anjaneya Temple → Bhadra PU College → Canara Bank → BIET Backside Gate → Shamanur → Batli Building → Bapuji Kalyana Mantapa → MBA College Cross → SS Layout → Bhantrubhavana → GMIT (Arrival)';

  static const String ringRoadVinobhanagarRouteName = 'GMIT – Ring Road / Vinobhanagar Route';
  static const String ringRoadVinobhanagarRouteStops =
      'GMIT (Departure) → Ring Road Circle → Perfect Driving School → Soukhyada Hospital → Water Tank → Gundi Circle → Vidyarthi Bhavan → KEB Circle → Jayadeva Circle → High School Field → Aruna Talkies → Vinobhanagara → Pooja Hotel → LIC Office Branch 2 → GMIT (Arrival)';

  static const String kondajjiRouteName = 'GMIT – Kondajji Route';
  static const String kondajjiRouteStops =
      'GMIT (Departure) → Kondajji → Kakkargolla → Avaragolla → Yeragunti → Ashok Nagara → RTO Office → Medplus → Sibara → Shivali Talkies → New Court → LIC Office → GMIT (Arrival)';

  static const List<BusRouteItem> items = [
    BusRouteItem(name: alurRouteName, stops: alurRouteStops),
    BusRouteItem(name: budihalRouteName, stops: budihalRouteStops),
    BusRouteItem(name: belludiRouteName, stops: belludiRouteStops),
    BusRouteItem(name: gutturRouteName, stops: gutturRouteStops),
    BusRouteItem(name: kumarapatnamRouteName, stops: kumarapatnamRouteStops),
    BusRouteItem(name: basapurRouteName, stops: basapurRouteStops),
    BusRouteItem(name: bhagirathiRamanagaraRouteName, stops: bhagirathiRamanagaraRouteStops),
    BusRouteItem(name: nittuvalliVidyanagarRouteName, stops: nittuvalliVidyanagarRouteStops),
    BusRouteItem(name: avaragereRouteName, stops: avaragereRouteStops),
    BusRouteItem(name: shamanurSsLayoutRouteName, stops: shamanurSsLayoutRouteStops),
    BusRouteItem(name: ringRoadVinobhanagarRouteName, stops: ringRoadVinobhanagarRouteStops),
    BusRouteItem(name: kondajjiRouteName, stops: kondajjiRouteStops),
  ];

  static String? normalizeRoute(String? raw) {
    if (raw == null) return null;
    final t = raw.trim();
    if (t.isEmpty) return null;
    for (final item in items) {
      if (t == item.name) return item.name;
    }
    if (t.contains('Alur')) return alurRouteName;
    if (t.contains('Budihal')) return budihalRouteName;
    if (t.contains('Belludi')) return belludiRouteName;
    if (t.contains('Guttur')) return gutturRouteName;
    if (t.contains('Kumarapatnam')) return kumarapatnamRouteName;
    if (t.contains('Basapur')) return basapurRouteName;
    if (t.contains('Bhagirathi') || t.contains('Ramanagara')) return bhagirathiRamanagaraRouteName;
    if (t.contains('Nittuvalli')) return nittuvalliVidyanagarRouteName;
    if (t.contains('Avaragere')) return avaragereRouteName;
    if (t.contains('Shamanur') || t.contains('SS Layout')) return shamanurSsLayoutRouteName;
    if (t.contains('Ring Road')) return ringRoadVinobhanagarRouteName;
    if (t.contains('Kondajji')) return kondajjiRouteName;
    return null;
  }

  static String? stopsFor(String? routeName) {
    final norm = normalizeRoute(routeName);
    if (norm == null) return null;
    for (final item in items) {
      if (item.name == norm) return item.stops;
    }
    return null;
  }
}
