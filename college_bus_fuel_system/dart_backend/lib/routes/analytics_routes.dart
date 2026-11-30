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

  return router;
}
