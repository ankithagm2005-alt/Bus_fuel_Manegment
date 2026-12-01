import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../db.dart';
import '../middleware/auth_middleware.dart';
import '../utils/date_utils.dart';
import '../utils/response_utils.dart';

Router analyticsRoutes() {
  final router = Router();

  // GET /api/analytics/overview
  router.get('/overview', (Request request) async {
    final authErr = checkRole(request, ['ADMIN']);
    if (authErr != null) return authErr;

    // 1. Approved Diesel totals
    final appRow = await DB.queryOne(
      "SELECT COALESCE(SUM(total_cost), 0) as spend, COALESCE(SUM(fuel_litres), 0) as litres "
      "FROM fuel_records WHERE status = 'APPROVED' AND fuel_type = 'DIESEL'",
    );
    final approvedSpend = double.tryParse(appRow?['spend']?.toString() ?? '0.0') ?? 0.0;
    final approvedLitres = double.tryParse(appRow?['litres']?.toString() ?? '0.0') ?? 0.0;

    // 1b. Current Month Approved Diesel Totals
    final nowIst = IstDateUtils.nowIst();
    final startOfMonthStr = '${nowIst.year}-${nowIst.month.toString().padLeft(2, '0')}-01 00:00:00';
    final nextMonth = nowIst.month == 12 ? 1 : nowIst.month + 1;
    final nextYear = nowIst.month == 12 ? nowIst.year + 1 : nowIst.year;
    final startOfNextMonthStr = '$nextYear-${nextMonth.toString().padLeft(2, '0')}-01 00:00:00';

    final monthRow = await DB.queryOne(
      "SELECT COALESCE(SUM(total_cost), 0) as spend, COALESCE(SUM(fuel_litres), 0) as litres "
      "FROM fuel_records WHERE status = 'APPROVED' AND fuel_type = 'DIESEL' AND bill_date >= :sm AND bill_date < :snm",
      {'sm': startOfMonthStr, 'snm': startOfNextMonthStr},
    );
    final monthSpend = double.tryParse(monthRow?['spend']?.toString() ?? '0.0') ?? 0.0;
    final monthLitres = double.tryParse(monthRow?['litres']?.toString() ?? '0.0') ?? 0.0;

    // 2. Pending queue
    final pendingRow = await DB.queryOne(
      "SELECT COUNT(*) as cnt, COALESCE(SUM(total_cost), 0) as spend FROM fuel_records WHERE status = 'PENDING'",
    );
    final pendingCount = int.tryParse(pendingRow?['cnt']?.toString() ?? '0') ?? 0;
    final pendingSpend = double.tryParse(pendingRow?['spend']?.toString() ?? '0.0') ?? 0.0;

    // Buses counts
    final totalBusesRow = await DB.queryOne('SELECT COUNT(*) as cnt FROM buses');
    final totalBuses = int.tryParse(totalBusesRow?['cnt']?.toString() ?? '0') ?? 0;
    final activeDieselRow = await DB.queryOne("SELECT COUNT(*) as cnt FROM buses WHERE status = 'ACTIVE' AND fuel_type = 'DIESEL'");
    final activeDieselBuses = int.tryParse(activeDieselRow?['cnt']?.toString() ?? '0') ?? 0;

    // Status distribution
    final statusCounts = <String, Map<String, dynamic>>{};
    for (final st in ['APPROVED', 'PENDING', 'REJECTED', 'CORRECTION_REQUIRED']) {
      final sRow = await DB.queryOne(
        'SELECT COUNT(*) as cnt, COALESCE(SUM(total_cost), 0) as spend FROM fuel_records WHERE status = :st',
        {'st': st},
      );
      statusCounts[st] = {
        'count': int.tryParse(sRow?['cnt']?.toString() ?? '0') ?? 0,
        'spend': double.tryParse(sRow?['spend']?.toString() ?? '0.0') ?? 0.0,
        'total_cost': double.tryParse(sRow?['spend']?.toString() ?? '0.0') ?? 0.0,
      };
    }

    // Bus efficiency
    final buses = await DB.queryRows('SELECT * FROM buses ORDER BY id ASC');
    final busEfficiency = <Map<String, dynamic>>[];
    double totalKmplSum = 0;
    int totalKmplCount = 0;

    for (final bus in buses) {
      final bid = int.parse(bus['id'].toString());
      final bRecRow = await DB.queryOne(
        "SELECT COALESCE(SUM(fuel_litres), 0) as lit, COALESCE(SUM(total_cost), 0) as sp "
        "FROM fuel_records WHERE bus_id = :bid AND status = 'APPROVED' AND fuel_type = 'DIESEL'",
        {'bid': bid},
      );
      final bLitres = double.tryParse(bRecRow?['lit']?.toString() ?? '0.0') ?? 0.0;
      final bSpend = double.tryParse(bRecRow?['sp']?.toString() ?? '0.0') ?? 0.0;

      final reliableRows = await DB.queryRows(
        "SELECT calculated_kmpl, distance_travelled_km FROM fuel_records "
        "WHERE bus_id = :bid AND status = 'APPROVED' AND fuel_type = 'DIESEL' AND is_mileage_reliable = 1",
        {'bid': bid},
      );

      double? avgKmpl;
      double distKm = 0;
      if (reliableRows.isNotEmpty) {
        final sumKmpl = reliableRows.fold<double>(0.0, (acc, r) => acc + (double.tryParse(r['calculated_kmpl']?.toString() ?? '0.0') ?? 0.0));
        avgKmpl = double.parse((sumKmpl / reliableRows.length).toStringAsFixed(2));
        distKm = reliableRows.fold<double>(0.0, (acc, r) => acc + (double.tryParse(r['distance_travelled_km']?.toString() ?? '0.0') ?? 0.0));
        distKm = double.parse(distKm.toStringAsFixed(2));

        totalKmplSum += sumKmpl;
        totalKmplCount += reliableRows.length;
      }

      busEfficiency.add({
        'bus_id': bid,
        'bus_number': bus['bus_number'],
        'registration_number': bus['registration_number'],
        'fuel_type': bus['fuel_type'] ?? 'DIESEL',
        'current_odometer': double.tryParse(bus['current_odometer']?.toString() ?? '0.0') ?? 0.0,
        'total_diesel_litres': double.parse(bLitres.toStringAsFixed(2)),
        'total_diesel_spend': double.parse(bSpend.toStringAsFixed(2)),
        'total_litres': double.parse(bLitres.toStringAsFixed(2)),
        'total_spend': double.parse(bSpend.toStringAsFixed(2)),
        'reliable_avg_kmpl': avgKmpl,
        'reliable_distance_km': distKm,
        'reliable_samples_count': reliableRows.length,
      });
    }

    final avgFleetKmpl = totalKmplCount > 0 ? double.parse((totalKmplSum / totalKmplCount).toStringAsFixed(2)) : null;

    // Recent submissions
    final recentRows = await DB.queryRows(
      'SELECT r.*, u.full_name as driver_name, b.bus_number '
      'FROM fuel_records r '
      'LEFT JOIN users u ON r.driver_id = u.id '
      'LEFT JOIN buses b ON r.bus_id = b.id '
      'ORDER BY r.created_at DESC LIMIT 5',
    );
    final recent = recentRows.map((r) => {
      'id': int.parse(r['id'].toString()),
      'reference_code': r['reference_code'],
      'bus_number': r['bus_number'],
      'driver_name': r['driver_name'],
      'fuel_litres': double.tryParse(r['fuel_litres']?.toString() ?? '0.0') ?? 0.0,
      'total_cost': double.tryParse(r['total_cost']?.toString() ?? '0.0') ?? 0.0,
      'status': r['status'],
      'bill_date': IstDateUtils.formatIsoUtc(r['bill_date']),
      'created_at': IstDateUtils.formatIsoUtc(r['created_at']),
      'created_at_ist': IstDateUtils.formatIstDateTime(r['created_at']),
    }).toList();

    return jsonResponse({
      'total_spend': double.parse(approvedSpend.toStringAsFixed(2)),
      'total_diesel_spend': double.parse(approvedSpend.toStringAsFixed(2)),
      'total_litres': double.parse(approvedLitres.toStringAsFixed(2)),
      'total_diesel_litres': double.parse(approvedLitres.toStringAsFixed(2)),
      'current_month_diesel_spend': double.parse(monthSpend.toStringAsFixed(2)),
      'current_month_diesel_litres': double.parse(monthLitres.toStringAsFixed(2)),
      'current_month_label': IstDateUtils.formatIstDate(nowIst),
      'pending_review_count': pendingCount,
      'pending_review_spend': double.parse(pendingSpend.toStringAsFixed(2)),
      'active_buses': activeDieselBuses,
      'total_buses': totalBuses,
      'average_fleet_kmpl': avgFleetKmpl,
      'average_diesel_kmpl': avgFleetKmpl,
      'status_distribution': statusCounts,
      'bus_efficiency': busEfficiency,
      'recent_submissions': recent,
    });
  });

  // GET /api/analytics/monthly-trends
  router.get('/monthly-trends', (Request request) async {
    final authErr = checkRole(request, ['ADMIN']);
    if (authErr != null) return authErr;

    final rows = await DB.queryRows(
      "SELECT * FROM fuel_records WHERE status IN ('APPROVED', 'PENDING', 'REJECTED') ORDER BY bill_date ASC",
    );

    final monthlyMap = <String, Map<String, dynamic>>{};
    for (final r in rows) {
      final billDate = IstDateUtils.parseDate(r['bill_date']) ?? DateTime.now();
      final monthKey = '${billDate.year}-${billDate.month.toString().padLeft(2, '0')}';

      if (!monthlyMap.containsKey(monthKey)) {
        final monthName = IstDateUtils.formatIstDate(billDate);
        monthlyMap[monthKey] = {
          'month': monthKey,
          'month_label': monthName,
          'approved_cost': 0.0,
          'approved_litres': 0.0,
          'approved_count': 0,
          'pending_cost': 0.0,
          'pending_litres': 0.0,
          'pending_count': 0,
          'rejected_count': 0,
          'diesel_litres': 0.0,
        };
      }

      final cost = double.tryParse(r['total_cost']?.toString() ?? '0.0') ?? 0.0;
      final lit = double.tryParse(r['fuel_litres']?.toString() ?? '0.0') ?? 0.0;
      final ftype = (r['fuel_type']?.toString() ?? 'DIESEL').toUpperCase();
      final st = r['status']?.toString() ?? '';

      if (st == 'APPROVED') {
        if (ftype == 'DIESEL') {
          monthlyMap[monthKey]!['approved_cost'] += cost;
          monthlyMap[monthKey]!['approved_litres'] += lit;
          monthlyMap[monthKey]!['approved_count'] += 1;
          monthlyMap[monthKey]!['diesel_litres'] += lit;
        }
      } else if (st == 'PENDING') {
        monthlyMap[monthKey]!['pending_cost'] += cost;
        monthlyMap[monthKey]!['pending_litres'] += lit;
        monthlyMap[monthKey]!['pending_count'] += 1;
      } else if (st == 'REJECTED') {
        monthlyMap[monthKey]!['rejected_count'] += 1;
      }
    }

    final results = <Map<String, dynamic>>[];
    final sortedKeys = monthlyMap.keys.toList()..sort();
    for (final k in sortedKeys) {
      final item = monthlyMap[k]!;
      item['approved_cost'] = double.parse(item['approved_cost'].toStringAsFixed(2));
      item['approved_litres'] = double.parse(item['approved_litres'].toStringAsFixed(2));
      item['pending_cost'] = double.parse(item['pending_cost'].toStringAsFixed(2));
      item['pending_litres'] = double.parse(item['pending_litres'].toStringAsFixed(2));
      item['diesel_litres'] = double.parse(item['diesel_litres'].toStringAsFixed(2));

      item['total_cost'] = item['approved_cost'];
      item['litres'] = item['approved_litres'];
      item['avg_rate'] = item['approved_litres'] > 0
          ? double.parse((item['approved_cost'] / item['approved_litres']).toStringAsFixed(2))
          : 0.0;
      results.add(item);
    }

    return jsonResponse({'monthly_trends': results});
  });

  // GET /api/analytics/bus-efficiency
  router.get('/bus-efficiency', (Request request) async {
    final authErr = checkRole(request, ['ADMIN']);
    if (authErr != null) return authErr;

    final buses = await DB.queryRows('SELECT * FROM buses ORDER BY id ASC');
    final busStats = <Map<String, dynamic>>[];

    for (final bus in buses) {
      final bid = int.parse(bus['id'].toString());
      final bRecRow = await DB.queryOne(
        "SELECT COALESCE(SUM(fuel_litres), 0) as lit, COALESCE(SUM(total_cost), 0) as sp "
        "FROM fuel_records WHERE bus_id = :bid AND status = 'APPROVED' AND fuel_type = 'DIESEL'",
        {'bid': bid},
      );
      final bLitres = double.tryParse(bRecRow?['lit']?.toString() ?? '0.0') ?? 0.0;
      final bSpend = double.tryParse(bRecRow?['sp']?.toString() ?? '0.0') ?? 0.0;

      final reliableRows = await DB.queryRows(
        "SELECT calculated_kmpl, distance_travelled_km FROM fuel_records "
        "WHERE bus_id = :bid AND status = 'APPROVED' AND fuel_type = 'DIESEL' AND is_mileage_reliable = 1",
        {'bid': bid},
      );

      double? avgKmpl;
      double distKm = 0;
      if (reliableRows.isNotEmpty) {
        final sumKmpl = reliableRows.fold<double>(0.0, (acc, r) => acc + (double.tryParse(r['calculated_kmpl']?.toString() ?? '0.0') ?? 0.0));
        avgKmpl = double.parse((sumKmpl / reliableRows.length).toStringAsFixed(2));
        distKm = reliableRows.fold<double>(0.0, (acc, r) => acc + (double.tryParse(r['distance_travelled_km']?.toString() ?? '0.0') ?? 0.0));
        distKm = double.parse(distKm.toStringAsFixed(2));
      }

      busStats.add({
        'bus_id': bid,
        'bus_number': bus['bus_number'],
        'registration_number': bus['registration_number'],
        'model_name': bus['model_name'],
        'fuel_type': bus['fuel_type'] ?? 'DIESEL',
        'current_odometer': double.tryParse(bus['current_odometer']?.toString() ?? '0.0') ?? 0.0,
        'total_litres': double.parse(bLitres.toStringAsFixed(2)),
        'total_diesel_litres': double.parse(bLitres.toStringAsFixed(2)),
        'total_spend': double.parse(bSpend.toStringAsFixed(2)),
        'total_diesel_spend': double.parse(bSpend.toStringAsFixed(2)),
        'reliable_avg_kmpl': avgKmpl,
        'reliable_distance_km': distKm,
        'reliable_samples_count': reliableRows.length,
      });
    }

    return jsonResponse({'bus_efficiency': busStats});
  });

  // GET /api/analytics/periodic-report
  router.get('/periodic-report', (Request request) async {
    final authErr = checkRole(request, ['ADMIN', 'VC']);
    if (authErr != null) return authErr;

    var period = (request.url.queryParameters['period'] ?? 'monthly').toLowerCase();
    final offset = int.tryParse(request.url.queryParameters['offset'] ?? '0') ?? 0;
    final startDateStr = request.url.queryParameters['start_date'];
    final endDateStr = request.url.queryParameters['end_date'];

    // Anchor date from latest fuel record or current UTC date
    final latestRow = await DB.queryOne('SELECT bill_date FROM fuel_records ORDER BY bill_date DESC LIMIT 1');
    final anchorDate = IstDateUtils.parseDate(latestRow?['bill_date']) ?? IstDateUtils.nowUtc();

    String sqlDt(DateTime dt) =>
        '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}';

    const monthNames = [
      '', 'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    const monthAbbr = [
      '', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    const dayAbbr = ['', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    String fmtCalDate(DateTime dt) => '${dt.day.toString().padLeft(2, '0')} ${monthAbbr[dt.month]} ${dt.year}';

    late DateTime startDt;
    late DateTime endDt;
    late String rangeLabel;
    final timeSeries = <Map<String, dynamic>>[];

    Future<Map<String, dynamic>> queryBucketTotals(DateTime bStart, DateTime bEnd) async {
      final rows = await DB.queryRows(
        'SELECT status, fuel_litres, total_cost FROM fuel_records WHERE bill_date >= :s AND bill_date <= :e',
        {'s': sqlDt(bStart), 'e': sqlDt(bEnd)},
      );
      double totCost = 0, apprCost = 0, totLit = 0, apprLit = 0;
      for (final r in rows) {
        final c = double.tryParse(r['total_cost']?.toString() ?? '0') ?? 0;
        final l = double.tryParse(r['fuel_litres']?.toString() ?? '0') ?? 0;
        totCost += c;
        totLit += l;
        if (r['status'] == 'APPROVED') {
          apprCost += c;
          apprLit += l;
        }
      }
      return {
        'totCost': double.parse(totCost.toStringAsFixed(2)),
        'apprCost': double.parse(apprCost.toStringAsFixed(2)),
        'totLit': double.parse(totLit.toStringAsFixed(2)),
        'apprLit': double.parse(apprLit.toStringAsFixed(2)),
        'count': rows.length,
      };
    }

    if (startDateStr != null && endDateStr != null && startDateStr.isNotEmpty && endDateStr.isNotEmpty) {
      final s = IstDateUtils.parseDate(startDateStr);
      final e = IstDateUtils.parseDate(endDateStr);
      if (s != null && e != null) {
        period = 'custom';
        startDt = DateTime.utc(s.year, s.month, s.day, 0, 0, 0);
        endDt = DateTime.utc(e.year, e.month, e.day, 23, 59, 59);
        rangeLabel = '${fmtCalDate(startDt)} – ${fmtCalDate(endDt)}';

        var cursor = startDt;
        var daysCount = 0;
        while (!cursor.isAfter(endDt) && daysCount < 60) {
          final dEnd = DateTime.utc(cursor.year, cursor.month, cursor.day, 23, 59, 59);
          final b = await queryBucketTotals(cursor, dEnd);
          final spend = (b['apprCost'] as double) > 0 ? b['apprCost'] : b['totCost'];
          final lit = (b['apprLit'] as double) > 0 ? b['apprLit'] : b['totLit'];
          timeSeries.add({
            'label': '${dayAbbr[cursor.weekday]}, ${monthAbbr[cursor.month]} ${cursor.day}',
            'short_label': '${cursor.day} ${monthAbbr[cursor.month]}',
            'date': '${cursor.year}-${cursor.month.toString().padLeft(2, '0')}-${cursor.day.toString().padLeft(2, '0')}',
            'spend': spend,
            'litres': lit,
            'total_cost': b['totCost'],
            'approved_cost': b['apprCost'],
            'fuel_litres': b['totLit'],
            'approved_litres': b['apprLit'],
            'requests_count': b['count'],
          });
          cursor = cursor.add(const Duration(days: 1));
          daysCount++;
        }
      }
    }

    if (period == 'weekly') {
      final target = anchorDate.add(Duration(days: 7 * offset));
      final monday = target.subtract(Duration(days: target.weekday - 1));
      startDt = DateTime.utc(monday.year, monday.month, monday.day, 0, 0, 0);
      endDt = startDt.add(const Duration(days: 6, hours: 23, minutes: 59, seconds: 59));
      rangeLabel = 'Week of ${fmtCalDate(startDt)} - ${fmtCalDate(endDt)}';

      for (var d = 0; d < 7; d++) {
        final dStart = startDt.add(Duration(days: d));
        final dEnd = DateTime.utc(dStart.year, dStart.month, dStart.day, 23, 59, 59);
        final b = await queryBucketTotals(dStart, dEnd);
        final spend = (b['apprCost'] as double) > 0 ? b['apprCost'] : b['totCost'];
        final lit = (b['apprLit'] as double) > 0 ? b['apprLit'] : b['totLit'];
        timeSeries.add({
          'label': '${dayAbbr[dStart.weekday]}, ${monthAbbr[dStart.month]} ${dStart.day}',
          'short_label': '${dayAbbr[dStart.weekday]} ${dStart.day}',
          'date': '${dStart.year}-${dStart.month.toString().padLeft(2, '0')}-${dStart.day.toString().padLeft(2, '0')}',
          'spend': spend,
          'litres': lit,
          'total_cost': b['totCost'],
          'approved_cost': b['apprCost'],
          'fuel_litres': b['totLit'],
          'approved_litres': b['apprLit'],
          'requests_count': b['count'],
        });
      }
    } else if (period == 'yearly') {
      final y = anchorDate.year + offset;
      startDt = DateTime.utc(y, 1, 1, 0, 0, 0);
      endDt = DateTime.utc(y, 12, 31, 23, 59, 59);
      rangeLabel = 'Calendar Year $y';

      for (var m = 1; m <= 12; m++) {
        final lastDay = DateTime.utc(y, m + 1, 0).day;
        final mStart = DateTime.utc(y, m, 1, 0, 0, 0);
        final mEnd = DateTime.utc(y, m, lastDay, 23, 59, 59);
        final b = await queryBucketTotals(mStart, mEnd);
        final spend = (b['apprCost'] as double) > 0 ? b['apprCost'] : b['totCost'];
        final lit = (b['apprLit'] as double) > 0 ? b['apprLit'] : b['totLit'];
        timeSeries.add({
          'label': monthNames[m],
          'short_label': monthAbbr[m],
          'date': '$y-${m.toString().padLeft(2, '0')}',
          'spend': spend,
          'litres': lit,
          'total_cost': b['totCost'],
          'approved_cost': b['apprCost'],
          'fuel_litres': b['totLit'],
          'approved_litres': b['apprLit'],
          'requests_count': b['count'],
        });
      }
    } else if (period != 'custom') {
      // Monthly (default)
      var y = anchorDate.year;
      var m = anchorDate.month + offset;
      while (m > 12) {
        m -= 12;
        y += 1;
      }
      while (m < 1) {
        m += 12;
        y -= 1;
      }
      final lastDay = DateTime.utc(y, m + 1, 0).day;
      startDt = DateTime.utc(y, m, 1, 0, 0, 0);
      endDt = DateTime.utc(y, m, lastDay, 23, 59, 59);
      rangeLabel = '${monthNames[m]} $y';

      final slices = <(int, int, String)>[
        (1, lastDay < 7 ? lastDay : 7, 'Week 1'),
        (8, lastDay < 14 ? lastDay : 14, 'Week 2'),
        (15, lastDay < 21 ? lastDay : 21, 'Week 3'),
        (22, lastDay < 28 ? lastDay : 28, 'Week 4'),
      ];
      if (lastDay > 28) {
        slices.add((29, lastDay, 'Week 5'));
      }

      for (final slice in slices) {
        final wStart = DateTime.utc(y, m, slice.$1, 0, 0, 0);
        final wEnd = DateTime.utc(y, m, slice.$2, 23, 59, 59);
        final b = await queryBucketTotals(wStart, wEnd);
        final spend = (b['apprCost'] as double) > 0 ? b['apprCost'] : b['totCost'];
        final lit = (b['apprLit'] as double) > 0 ? b['apprLit'] : b['totLit'];
        timeSeries.add({
          'label': '${slice.$3} ($m/${slice.$1} - $m/${slice.$2})',
          'short_label': '${slice.$3} (${slice.$1}-${slice.$2})',
          'date': '$y-${m.toString().padLeft(2, '0')}-${slice.$1.toString().padLeft(2, '0')}',
          'spend': spend,
          'litres': lit,
          'total_cost': b['totCost'],
          'approved_cost': b['apprCost'],
          'fuel_litres': b['totLit'],
          'approved_litres': b['apprLit'],
          'requests_count': b['count'],
        });
      }
    }

    // Fetch period records with bus & driver joins
    final periodRecords = await DB.queryRows(
      'SELECT r.*, u.full_name as driver_name, u.username as driver_username, '
      'b.bus_number, b.registration_number, b.model_name, b.fuel_type as bus_fuel_type '
      'FROM fuel_records r '
      'LEFT JOIN users u ON r.driver_id = u.id '
      'LEFT JOIN buses b ON r.bus_id = b.id '
      'WHERE r.bill_date >= :s AND r.bill_date <= :e '
      'ORDER BY r.bill_date DESC, r.id DESC',
      {'s': sqlDt(startDt), 'e': sqlDt(endDt)},
    );

    double totalFuelIssued = 0, totalSpendAll = 0;
    double approvedFuel = 0, approvedSpend = 0, pendingSpend = 0;
    int approvedCount = 0, pendingCount = 0, rejectedCount = 0, correctionCount = 0;
    final distinctBuses = <int>{};
    final distinctDrivers = <int>{};
    final busMap = <int, Map<String, dynamic>>{};

    for (final r in periodRecords) {
      final lit = double.tryParse(r['fuel_litres']?.toString() ?? '0') ?? 0;
      final cost = double.tryParse(r['total_cost']?.toString() ?? '0') ?? 0;
      final odo = double.tryParse(r['odometer_reading']?.toString() ?? '0') ?? 0;
      final st = (r['status']?.toString() ?? '').toUpperCase();
      final bid = int.tryParse(r['bus_id']?.toString() ?? '0') ?? 0;
      final did = int.tryParse(r['driver_id']?.toString() ?? '0') ?? 0;

      totalFuelIssued += lit;
      totalSpendAll += cost;
      if (bid > 0) distinctBuses.add(bid);
      if (did > 0) distinctDrivers.add(did);

      if (st == 'APPROVED') {
        approvedCount++;
        approvedFuel += lit;
        approvedSpend += cost;
      } else if (st == 'PENDING') {
        pendingCount++;
        pendingSpend += cost;
      } else if (st == 'REJECTED') {
        rejectedCount++;
      } else if (st == 'CORRECTION_REQUIRED') {
        correctionCount++;
      }

      if (!busMap.containsKey(bid)) {
        busMap[bid] = {
          'bus_id': bid,
          'bus_number': r['bus_number'] ?? 'Bus #$bid',
          'registration_number': r['registration_number'] ?? '',
          'model_name': r['model_name'] ?? 'Heavy Bus',
          'fuel_type': r['fuel_type'] ?? r['bus_fuel_type'] ?? 'DIESEL',
          'total_litres': 0.0,
          'approved_litres': 0.0,
          'total_cost': 0.0,
          'approved_cost': 0.0,
          'requests_count': 0,
          'approved_count': 0,
          'odo_min': odo,
          'odo_max': odo,
        };
      }
      final bm = busMap[bid]!;
      bm['total_litres'] = (bm['total_litres'] as double) + lit;
      bm['total_cost'] = (bm['total_cost'] as double) + cost;
      bm['requests_count'] = (bm['requests_count'] as int) + 1;
      if (odo < (bm['odo_min'] as double)) bm['odo_min'] = odo;
      if (odo > (bm['odo_max'] as double)) bm['odo_max'] = odo;
      if (st == 'APPROVED') {
        bm['approved_litres'] = (bm['approved_litres'] as double) + lit;
        bm['approved_cost'] = (bm['approved_cost'] as double) + cost;
        bm['approved_count'] = (bm['approved_count'] as int) + 1;
      }
    }

    final busWise = busMap.values.map((bm) {
      final dist = ((bm['odo_max'] as double) - (bm['odo_min'] as double)).clamp(0.0, double.infinity);
      final appLit = bm['approved_litres'] as double;
      final avgKmpl = (appLit > 0 && dist > 0) ? double.parse((dist / appLit).toStringAsFixed(2)) : null;
      return {
        'bus_id': bm['bus_id'],
        'bus_number': bm['bus_number'],
        'registration_number': bm['registration_number'],
        'model_name': bm['model_name'],
        'fuel_type': bm['fuel_type'],
        'total_litres': double.parse((bm['total_litres'] as double).toStringAsFixed(2)),
        'approved_litres': double.parse(appLit.toStringAsFixed(2)),
        'total_cost': double.parse((bm['total_cost'] as double).toStringAsFixed(2)),
        'total_spend': double.parse((bm['total_cost'] as double).toStringAsFixed(2)),
        'approved_cost': double.parse((bm['approved_cost'] as double).toStringAsFixed(2)),
        'requests_count': bm['requests_count'],
        'approved_count': bm['approved_count'],
        'distance_km': double.parse(dist.toStringAsFixed(2)),
        'average_kmpl': avgKmpl,
      };
    }).toList()
      ..sort((a, b) => (b['total_cost'] as double).compareTo(a['total_cost'] as double));

    final avgRate = totalFuelIssued > 0 ? double.parse((totalSpendAll / totalFuelIssued).toStringAsFixed(2)) : 0.0;

    return jsonResponse({
      'period': period,
      'offset': offset,
      'range_label': rangeLabel,
      'start_date': sqlDt(startDt).substring(0, 10),
      'end_date': sqlDt(endDt).substring(0, 10),
      'summary': {
        'total_requests': periodRecords.length,
        'total_fuel_issued': double.parse(totalFuelIssued.toStringAsFixed(2)),
        'total_fuel_consumption': double.parse(approvedFuel.toStringAsFixed(2)),
        'total_expenditure': double.parse(approvedSpend.toStringAsFixed(2)),
        'total_spend_all': double.parse(totalSpendAll.toStringAsFixed(2)),
        'pending_expenditure': double.parse(pendingSpend.toStringAsFixed(2)),
        'buses_served': distinctBuses.length,
        'drivers_active': distinctDrivers.length,
        'average_rate': avgRate,
        'approved_count': approvedCount,
        'pending_count': pendingCount,
        'rejected_count': rejectedCount,
        'correction_count': correctionCount,
      },
      'time_series': timeSeries,
      'bus_wise': busWise,
    });
  });

  return router;
}
