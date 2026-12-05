import 'dart:convert';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../db.dart';
import '../middleware/auth_middleware.dart';
import '../services/pdf_service.dart';
import '../utils/auth_helpers.dart';
import '../utils/date_utils.dart';
import '../utils/response_utils.dart';

const _bunkTicketQuery = '''
SELECT t.*, 
       u.full_name as driver_name, u.username as driver_username, u.phone_number as driver_phone,
       b.bus_number, b.registration_number, b.fuel_tank_capacity, b.fuel_type as bus_fuel_type,
       r.full_name as reviewer_name,
       bunk.full_name as bunk_name
FROM fuel_tickets t
LEFT JOIN users u ON t.driver_id = u.id
LEFT JOIN buses b ON t.bus_id = b.id
LEFT JOIN users r ON t.reviewed_by = r.id
LEFT JOIN users bunk ON t.bunk_user_id = bunk.id
''';

const _scannedBillsQuery = '''
SELECT sb.*,
       u.username as driver_username, u.phone_number as driver_phone,
       b.registration_number as bus_registration
FROM bunk_scanned_bills sb
LEFT JOIN users u ON sb.driver_id = u.id
LEFT JOIN buses b ON sb.bus_id = b.id
''';

Future<double> _latestFuelRateForType(String fuelType) async {
  final ft = fuelType.trim().toUpperCase();
  final rateRow = await DB.queryOne(
    'SELECT rate_per_litre FROM fuel_records WHERE UPPER(fuel_type) = :ft AND rate_per_litre > 0 ORDER BY id DESC LIMIT 1',
    {'ft': ft},
  );
  final parsed = double.tryParse(rateRow?['rate_per_litre']?.toString() ?? '');
  if (parsed != null && parsed > 0) return parsed;
  if (ft == 'PETROL') return 102.0;
  if (ft == 'CNG') return 85.0;
  return 90.0;
}

Map<String, dynamic> _mapScannedBill(Map<String, dynamic> r) {
  return {
    'id': int.parse(r['id'].toString()),
    'bill_number': r['bill_number']?.toString() ?? '',
    'ticket_id': int.parse(r['ticket_id'].toString()),
    'ticket_number': r['ticket_number']?.toString() ?? '',
    'driver_id': int.parse(r['driver_id'].toString()),
    'driver_name': r['driver_name']?.toString() ?? '',
    'driver_username': r['driver_username']?.toString() ?? '',
    'driver_phone': r['driver_phone']?.toString() ?? '',
    'bus_id': int.parse(r['bus_id'].toString()),
    'bus_number': r['bus_number']?.toString() ?? '',
    'bus_registration': r['bus_registration']?.toString() ?? '',
    'bunk_user_id': int.parse(r['bunk_user_id'].toString()),
    'fuel_station_name': r['fuel_station_name']?.toString() ?? '',
    'fuel_type': r['fuel_type']?.toString() ?? 'DIESEL',
    'fuel_quantity': double.tryParse(r['fuel_quantity']?.toString() ?? '0') ?? 0.0,
    'rate_per_litre': double.tryParse(r['rate_per_litre']?.toString() ?? '0') ?? 0.0,
    'fuel_amount': double.tryParse(r['fuel_amount']?.toString() ?? '0') ?? 0.0,
    'bill_details': r['bill_details']?.toString() ?? '',
    'status': r['status']?.toString() ?? 'SCANNED',
    'scanned_at': IstDateUtils.formatIsoUtc(r['scanned_at']),
    'scanned_at_ist': IstDateUtils.formatIstDateTime(r['scanned_at']),
  };
}

String _sqlDt(DateTime dt) =>
    '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
    '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}';

Future<Map<String, dynamic>> _computeBunkAnalytics({
  required UserContext attendant,
  required String period,
  required int offset,
}) async {
  final normalizedPeriod = (period == 'weekly' || period == 'yearly') ? period : 'monthly';
  final isAdmin = attendant.role == 'ADMIN';
  final bunkFilter = isAdmin ? '1=1' : 'sb.bunk_user_id = :bunk_id';
  final baseParams = isAdmin ? <String, dynamic>{} : <String, dynamic>{'bunk_id': attendant.id};

  final latestRow = await DB.queryOne(
    'SELECT sb.scanned_at FROM bunk_scanned_bills sb WHERE $bunkFilter ORDER BY sb.scanned_at DESC LIMIT 1',
    baseParams,
  );
  final anchorDate = IstDateUtils.parseDate(latestRow?['scanned_at']) ?? IstDateUtils.nowUtc();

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

  Future<Map<String, dynamic>> bucketStats(DateTime bStart, DateTime bEnd) async {
    final p = <String, dynamic>{...baseParams, 's': _sqlDt(bStart), 'e': _sqlDt(bEnd)};
    final row = await DB.queryOne(
      'SELECT COUNT(*) as cnt, COALESCE(SUM(sb.fuel_quantity), 0) as qty, COALESCE(SUM(sb.fuel_amount), 0) as amt '
      'FROM bunk_scanned_bills sb WHERE $bunkFilter AND sb.scanned_at >= :s AND sb.scanned_at <= :e',
      p,
    );
    return {
      'cnt': int.tryParse(row?['cnt']?.toString() ?? '0') ?? 0,
      'qty': double.parse((double.tryParse(row?['qty']?.toString() ?? '0') ?? 0.0).toStringAsFixed(2)),
      'amt': double.parse((double.tryParse(row?['amt']?.toString() ?? '0') ?? 0.0).toStringAsFixed(2)),
    };
  }

  late DateTime startDt;
  late DateTime endDt;
  late String rangeLabel;
  late String chartTitle;
  final timeSeries = <Map<String, dynamic>>[];

  if (normalizedPeriod == 'weekly') {
    final target = anchorDate.add(Duration(days: 7 * offset));
    final monday = target.subtract(Duration(days: target.weekday - 1));
    startDt = DateTime.utc(monday.year, monday.month, monday.day, 0, 0, 0);
    endDt = startDt.add(const Duration(days: 6, hours: 23, minutes: 59, seconds: 59));
    rangeLabel = 'Week of ${fmtCalDate(startDt)} – ${fmtCalDate(endDt)}';
    chartTitle = 'Day-wise Fuel Consumption & Amount';

    for (var d = 0; d < 7; d++) {
      final dStart = startDt.add(Duration(days: d));
      final dEnd = DateTime.utc(dStart.year, dStart.month, dStart.day, 23, 59, 59);
      final b = await bucketStats(dStart, dEnd);
      timeSeries.add({
        'label': '${dayAbbr[dStart.weekday]}, ${monthAbbr[dStart.month]} ${dStart.day}',
        'short_label': '${dayAbbr[dStart.weekday]} ${dStart.day}',
        'quantity': b['qty'],
        'amount': b['amt'],
        'tickets_count': b['cnt'],
      });
    }
  } else if (normalizedPeriod == 'yearly') {
    final y = anchorDate.year + offset;
    startDt = DateTime.utc(y, 1, 1, 0, 0, 0);
    endDt = DateTime.utc(y, 12, 31, 23, 59, 59);
    rangeLabel = 'Year $y';
    chartTitle = 'Year-wise Fuel Consumption & Amount';

    for (var yr = y - 4; yr <= y; yr++) {
      final yStart = DateTime.utc(yr, 1, 1, 0, 0, 0);
      final yEnd = DateTime.utc(yr, 12, 31, 23, 59, 59);
      final b = await bucketStats(yStart, yEnd);
      timeSeries.add({
        'label': 'Year $yr',
        'short_label': '$yr',
        'quantity': b['qty'],
        'amount': b['amt'],
        'tickets_count': b['cnt'],
      });
    }
  } else {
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
    chartTitle = 'Month-wise Fuel Consumption & Amount ($y)';

    for (var mo = 1; mo <= 12; mo++) {
      final moLast = DateTime.utc(y, mo + 1, 0).day;
      final mStart = DateTime.utc(y, mo, 1, 0, 0, 0);
      final mEnd = DateTime.utc(y, mo, moLast, 23, 59, 59);
      final b = await bucketStats(mStart, mEnd);
      timeSeries.add({
        'label': '${monthNames[mo]} $y',
        'short_label': monthAbbr[mo],
        'quantity': b['qty'],
        'amount': b['amt'],
        'tickets_count': b['cnt'],
      });
    }
  }

  final periodParams = <String, dynamic>{...baseParams, 's': _sqlDt(startDt), 'e': _sqlDt(endDt)};
  final periodRows = await DB.queryRows(
    '$_scannedBillsQuery WHERE $bunkFilter AND sb.scanned_at >= :s AND sb.scanned_at <= :e ORDER BY sb.scanned_at DESC, sb.id DESC',
    periodParams,
  );

  final records = periodRows.map(_mapScannedBill).toList();
  final distinctDrivers = <int>{};
  final distinctBuses = <int>{};
  double totalQty = 0;
  double totalAmt = 0;
  int dispensedCount = 0;
  int scannedOnlyCount = 0;

  final ftMap = <String, Map<String, dynamic>>{};

  for (final rec in records) {
    distinctDrivers.add(rec['driver_id'] as int);
    distinctBuses.add(rec['bus_id'] as int);
    final qty = rec['fuel_quantity'] as double;
    final amt = rec['fuel_amount'] as double;
    final st = (rec['status']?.toString() ?? '').toUpperCase();
    final ft = (rec['fuel_type']?.toString() ?? 'DIESEL').toUpperCase();

    totalQty += qty;
    totalAmt += amt;
    if (st == 'DISPENSED') {
      dispensedCount++;
    } else {
      scannedOnlyCount++;
    }

    final bucket = ftMap.putIfAbsent(ft, () => {
      'fuel_type': ft,
      'tickets_count': 0,
      'total_quantity': 0.0,
      'total_amount': 0.0,
    });
    bucket['tickets_count'] = (bucket['tickets_count'] as int) + 1;
    bucket['total_quantity'] = (bucket['total_quantity'] as double) + qty;
    bucket['total_amount'] = (bucket['total_amount'] as double) + amt;
  }

  final fuelTypeStats = ftMap.values.map((ft) {
    final q = ft['total_quantity'] as double;
    final a = ft['total_amount'] as double;
    final share = totalQty > 0 ? (q / totalQty) * 100.0 : 0.0;
    return {
      'fuel_type': ft['fuel_type'],
      'tickets_count': ft['tickets_count'],
      'total_quantity': double.parse(q.toStringAsFixed(2)),
      'total_amount': double.parse(a.toStringAsFixed(2)),
      'share_percent': double.parse(share.toStringAsFixed(1)),
    };
  }).toList()
    ..sort((a, b) => (b['total_quantity'] as double).compareTo(a['total_quantity'] as double));

  final avgQty = records.isNotEmpty ? (totalQty / records.length) : 0.0;
  final avgRate = totalQty > 0 ? (totalAmt / totalQty) : 0.0;

  return {
    'period': normalizedPeriod,
    'offset': offset,
    'range_label': rangeLabel,
    'chart_title': chartTitle,
    'start_date': _sqlDt(startDt).substring(0, 10),
    'end_date': _sqlDt(endDt).substring(0, 10),
    'summary': {
      'total_drivers_served': distinctDrivers.length,
      'total_tickets_scanned': records.length,
      'total_fuel_quantity': double.parse(totalQty.toStringAsFixed(2)),
      'total_fuel_amount': double.parse(totalAmt.toStringAsFixed(2)),
      'average_quantity': double.parse(avgQty.toStringAsFixed(2)),
      'average_rate': double.parse(avgRate.toStringAsFixed(2)),
      'buses_fueled': distinctBuses.length,
      'dispensed_count': dispensedCount,
      'scanned_only_count': scannedOnlyCount,
    },
    'fuel_type_stats': fuelTypeStats,
    'time_series': timeSeries,
    'records': records,
  };
}

Router bunkRoutes() {
  final router = Router();

  // GET /api/bunk/verify-ticket/<token>
  // Verifies QR token and persists scanned bill idempotently (preventing duplicate rows).
  router.get('/verify-ticket/<token>', (Request request, String token) async {
    final authErr = checkRole(request, ['PETROL_BUNK', 'ADMIN']);
    if (authErr != null) return authErr;
    final attendant = getCurrentUser(request)!;

    final trimmedToken = token.trim();
    if (trimmedToken.isEmpty) {
      return errorResponse('QR token is required.', statusCode: 400);
    }

    final row = await DB.queryOne('$_bunkTicketQuery WHERE t.qr_token = :token', {'token': trimmedToken});
    if (row == null) {
      return errorResponse('Invalid or unrecognized QR code.', statusCode: 404);
    }

    final status = row['status']?.toString() ?? '';
    final ticketNumber = row['ticket_number']?.toString() ?? '';
    final ticketId = int.parse(row['id'].toString());

    if (status == 'REJECTED') {
      final reason = row['rejection_reason'] != null ? ' Reason: ${row['rejection_reason']}' : '';
      return errorResponse('This fuel ticket has been rejected by Fleet Administration.$reason', statusCode: 403);
    }
    if (status == 'PENDING') {
      return errorResponse('This fuel ticket is currently pending Administrator approval.', statusCode: 400);
    }
    if (status != 'APPROVED' && status != 'BILL_SUBMITTED') {
      return errorResponse('Ticket status is $status; not eligible for fuel dispensing.', statusCode: 400);
    }

    final rawExpiry = row['qr_expires_at'];
    if (rawExpiry == null) {
      return errorResponse('This fuel ticket does not have a valid QR expiration date. Verification rejected.', statusCode: 410);
    }
    final expiresAt = IstDateUtils.parseDate(rawExpiry);
    if (expiresAt == null || !IstDateUtils.nowUtc().isBefore(expiresAt)) {
      final formattedExp = expiresAt != null ? '${IstDateUtils.formatIstDateTime(expiresAt)} IST' : 'the specified deadline';
      return errorResponse('This fuel ticket QR expired on $formattedExp. Please ask the driver to request a new ticket.', statusCode: 410);
    }

    final dispenseStatus = row['dispense_status']?.toString() ?? 'NOT_DISPENSED';
    if (dispenseStatus == 'DISPENSED') {
      final dispTime = IstDateUtils.formatIstDateTime(row['dispensed_at']);
      final bunkStation = row['bunk_name'] ?? 'Authorized Station';
      return errorResponse('This QR code was already fulfilled on $dispTime by $bunkStation. Duplicate use is prohibited.', statusCode: 409);
    }

    final requestedLitres = double.tryParse(row['requested_litres']?.toString() ?? '0.0') ?? 0.0;
    final fuelType = (row['fuel_type']?.toString() ?? 'DIESEL').toUpperCase();
    final rate = await _latestFuelRateForType(fuelType);
    final estimatedAmount = double.parse((requestedLitres * rate).toStringAsFixed(2));
    final busNumber = row['bus_number']?.toString() ?? '';
    final busReg = row['registration_number']?.toString() ?? '';
    final driverName = row['driver_name']?.toString() ?? 'Driver';
    final driverId = int.parse(row['driver_id'].toString());
    final busId = int.parse(row['bus_id'].toString());
    final stationName = attendant.fullName.isNotEmpty ? attendant.fullName : attendant.username;
    final billNumber = 'SB-${ticketNumber.replaceFirst('TK-', '')}';
    final odo = double.tryParse(row['odometer_reading']?.toString() ?? '0.0') ?? 0.0;

    final now = IstDateUtils.nowUtc();
    final nowStr = _sqlDt(now);
    final scanDetails = 'QR scanned for $ticketNumber • Vehicle $busNumber ($busReg) • Authorized ${requestedLitres.toStringAsFixed(2)} L $fuelType @ Rs. ${rate.toStringAsFixed(2)}/L • Odometer ${odo.toStringAsFixed(0)} km';

    // Idempotent insert: UNIQUE KEY uq_bsb_ticket_id ensures duplicates are never created
    final insertRes = await DB.execute('''
      INSERT IGNORE INTO bunk_scanned_bills
        (bill_number, ticket_id, ticket_number, driver_id, driver_name, bus_id, bus_number, bunk_user_id, fuel_station_name, fuel_type, fuel_quantity, rate_per_litre, fuel_amount, bill_details, status, scanned_at)
      VALUES
        (:bn, :tid, :tn, :did, :dname, :bid, :bnum, :bkid, :stname, :ft, :qty, :rate, :amt, :det, 'SCANNED', :sa)
    ''', {
      'bn': billNumber,
      'tid': ticketId,
      'tn': ticketNumber,
      'did': driverId,
      'dname': driverName,
      'bid': busId,
      'bnum': busNumber,
      'bkid': attendant.id,
      'stname': stationName,
      'ft': fuelType,
      'qty': requestedLitres,
      'rate': rate,
      'amt': estimatedAmount,
      'det': scanDetails,
      'sa': nowStr,
    });

    // Automatically mark the fuel ticket as Scanned in MySQL when Bunk scans QR
    await DB.execute(
      'UPDATE fuel_tickets SET is_scanned = 1, scanned_at = COALESCE(scanned_at, :sa) WHERE id = :tid',
      {'sa': nowStr, 'tid': ticketId},
    );

    if (insertRes.affectedRows == BigInt.one) {
      await AuthHelpers.logAuditAction(
        userId: attendant.id,
        userRole: attendant.role,
        action: 'BUNK_QR_SCANNED',
        entityType: 'FUEL_TICKET',
        entityId: ticketId,
        moduleName: 'Fuel Tickets',
        previousState: {'scan_status': 'Not Scanned'},
        newState: {'scan_status': 'Scanned', 'station': stationName},
        details: "Station '$stationName' scanned QR for Ticket $ticketNumber (Driver #$driverId $driverName, Bus #$busNumber).",
      );
    }

    final billRow = await DB.queryOne('$_scannedBillsQuery WHERE sb.ticket_id = :tid', {'tid': ticketId});

    return jsonResponse({
      'valid': true,
      'already_scanned': insertRes.affectedRows == BigInt.zero,
      'scanned_bill': billRow != null ? _mapScannedBill(billRow) : null,
      'ticket': {
        'id': ticketId,
        'ticket_number': ticketNumber,
        'driver_id': driverId,
        'bus_id': busId,
        'bus_number': busNumber,
        'bus_registration': busReg,
        'fuel_type': fuelType,
        'driver_name': driverName,
        'driver_phone': row['driver_phone'] ?? '',
        'requested_litres': requestedLitres,
        'approved_litres': requestedLitres,
        'rate_per_litre': rate,
        'estimated_amount': estimatedAmount,
        'fuel_station_name': stationName,
        'odometer_reading': odo,
        'dispense_status': dispenseStatus,
        'qr_expires_at': IstDateUtils.formatIsoUtc(rawExpiry),
        'qr_expires_at_ist': IstDateUtils.formatIstDateTime(rawExpiry),
      }
    });
  });

  // POST /api/bunk/confirm-dispense
  router.post('/confirm-dispense', (Request request) async {
    final authErr = checkRole(request, ['PETROL_BUNK', 'ADMIN']);
    if (authErr != null) return authErr;
    final attendant = getCurrentUser(request)!;

    final body = await request.readAsString();
    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      return errorResponse('Malformed JSON body.', statusCode: 400);
    }

    final token = data['qr_token']?.toString().trim() ?? '';
    if (token.isEmpty) {
      return errorResponse('qr_token is required.', statusCode: 400);
    }

    final rawLitres = data['dispensed_litres'];
    if (rawLitres != null) {
      final parsedLitres = double.tryParse(rawLitres.toString()) ?? 0.0;
      if (parsedLitres <= 0) {
        return errorResponse('Dispensed fuel quantity must be greater than 0 litres.', statusCode: 400);
      }
    }

    final row = await DB.queryOne('$_bunkTicketQuery WHERE t.qr_token = :token', {'token': token});
    if (row == null) {
      return errorResponse('Invalid or unrecognized QR token.', statusCode: 404);
    }

    final ticketId = int.parse(row['id'].toString());
    final status = row['status']?.toString() ?? '';
    final ticketNumber = row['ticket_number']?.toString() ?? '';
    final requestedLitres = double.tryParse(row['requested_litres']?.toString() ?? '0.0') ?? 0.0;
    final dispensedLitres = rawLitres != null
        ? (double.tryParse(rawLitres.toString()) ?? requestedLitres)
        : requestedLitres;
    final busNumber = row['bus_number']?.toString() ?? '';
    final busReg = row['registration_number']?.toString() ?? '';
    final driverId = int.parse(row['driver_id'].toString());
    final driverName = row['driver_name']?.toString() ?? 'Driver';
    final busId = int.parse(row['bus_id'].toString());
    final fuelType = (row['fuel_type']?.toString() ?? 'DIESEL').toUpperCase();

    if (status != 'APPROVED') {
      return errorResponse('Ticket status is $status; cannot confirm fuel dispensing.', statusCode: 400);
    }

    final rawExpiry = row['qr_expires_at'];
    if (rawExpiry == null) {
      return errorResponse('Cannot dispense: This fuel ticket does not have a valid QR expiration date.', statusCode: 410);
    }
    final expiresAt = IstDateUtils.parseDate(rawExpiry);
    if (expiresAt == null || !IstDateUtils.nowUtc().isBefore(expiresAt)) {
      final formattedExp = expiresAt != null ? '${IstDateUtils.formatIstDateTime(expiresAt)} IST' : 'the specified deadline';
      return errorResponse('Cannot dispense: This fuel ticket QR code expired on $formattedExp.', statusCode: 410);
    }

    final dispenseStatus = row['dispense_status']?.toString() ?? 'NOT_DISPENSED';
    if (dispenseStatus == 'DISPENSED') {
      final dispTime = IstDateUtils.formatIstDateTime(row['dispensed_at']);
      final bunkStation = row['bunk_name'] ?? 'Authorized Station';
      return errorResponse('This QR code was already fulfilled on $dispTime by $bunkStation. Duplicate confirmation is rejected.', statusCode: 409);
    }

    if (dispensedLitres > requestedLitres) {
      return errorResponse(
        'Dispensed quantity ($dispensedLitres L) exceeds maximum approved limit ($requestedLitres L).',
        statusCode: 400,
      );
    }

    final suppliedRate = double.tryParse(data['rate_per_litre']?.toString() ?? '');
    final rate = (suppliedRate != null && suppliedRate > 0) ? suppliedRate : await _latestFuelRateForType(fuelType);
    final suppliedAmount = double.tryParse(data['fuel_amount']?.toString() ?? '');
    final finalAmount = (suppliedAmount != null && suppliedAmount > 0)
        ? double.parse(suppliedAmount.toStringAsFixed(2))
        : double.parse((dispensedLitres * rate).toStringAsFixed(2));

    final now = IstDateUtils.nowUtc();
    final nowStr = _sqlDt(now);

    final affected = await DB.execute(
      'UPDATE fuel_tickets '
      'SET dispense_status = "DISPENSED", '
      '    is_scanned = 1, '
      '    scanned_at = COALESCE(scanned_at, :now), '
      '    dispensed_litres = :litres, '
      '    bunk_user_id = :bunk_uid, '
      '    dispensed_at = :now, '
      '    updated_at = :now '
      'WHERE qr_token = :token '
      '  AND status = "APPROVED" '
      '  AND dispense_status = "NOT_DISPENSED" '
      '  AND qr_expires_at IS NOT NULL '
      '  AND qr_expires_at > :now',
      {
        'litres': dispensedLitres,
        'bunk_uid': attendant.id,
        'now': nowStr,
        'token': token,
      },
    );

    if (affected.affectedRows != BigInt.from(1)) {
      return errorResponse('Dispense confirmation failed: The ticket was already fulfilled, expired, or modified concurrently.', statusCode: 409);
    }

    final stationName = attendant.fullName.isNotEmpty ? attendant.fullName : attendant.username;
    final billNumber = 'SB-${ticketNumber.replaceFirst('TK-', '')}';
    final suppliedOdo = double.tryParse(data['odometer_reading']?.toString() ?? '');
    final ticketOdo = double.tryParse(row['odometer_reading']?.toString() ?? '0.0') ?? 0.0;
    final odo = (suppliedOdo != null && suppliedOdo > 0) ? suppliedOdo : ticketOdo;
    final finalDetails = 'Dispensed ${dispensedLitres.toStringAsFixed(2)} L $fuelType @ Rs. ${rate.toStringAsFixed(2)}/L (Total Rs. ${finalAmount.toStringAsFixed(2)}) for Ticket $ticketNumber • Vehicle $busNumber ($busReg) • Odometer ${odo.toStringAsFixed(0)} km';

    if (odo > 0) {
      await DB.execute(
        'UPDATE buses SET current_odometer = :odo, updated_at = :now WHERE id = :bid',
        {'odo': odo, 'now': nowStr, 'bid': busId},
      );
    }

    await DB.execute('''
      INSERT INTO bunk_scanned_bills
        (bill_number, ticket_id, ticket_number, driver_id, driver_name, bus_id, bus_number, bunk_user_id, fuel_station_name, fuel_type, fuel_quantity, rate_per_litre, fuel_amount, bill_details, status, scanned_at)
      VALUES
        (:bn, :tid, :tn, :did, :dname, :bid, :bnum, :bkid, :stname, :ft, :qty, :rate, :amt, :det, 'DISPENSED', :sa)
      ON DUPLICATE KEY UPDATE
        fuel_quantity = VALUES(fuel_quantity),
        rate_per_litre = VALUES(rate_per_litre),
        fuel_amount = VALUES(fuel_amount),
        bill_details = VALUES(bill_details),
        fuel_station_name = VALUES(fuel_station_name),
        bunk_user_id = VALUES(bunk_user_id),
        status = 'DISPENSED'
    ''', {
      'bn': billNumber,
      'tid': ticketId,
      'tn': ticketNumber,
      'did': driverId,
      'dname': driverName,
      'bid': busId,
      'bnum': busNumber,
      'bkid': attendant.id,
      'stname': stationName,
      'ft': fuelType,
      'qty': dispensedLitres,
      'rate': rate,
      'amt': finalAmount,
      'det': finalDetails,
      'sa': nowStr,
    });

    await AuthHelpers.logAuditAction(
      userId: attendant.id,
      userRole: attendant.role,
      action: 'BUNK_FUEL_DISPENSED',
      entityType: 'FUEL_TICKET',
      entityId: ticketId,
      details: "Station '$stationName' (User #${attendant.id}) confirmed dispensing ${dispensedLitres}L of $fuelType (Rs. $finalAmount) for Ticket $ticketNumber (Bus #$busNumber).",
    );

    return jsonResponse({
      'message': '$fuelType dispensing successfully recorded.',
      'bill_number': billNumber,
      'ticket_number': ticketNumber,
      'driver_id': driverId,
      'driver_name': driverName,
      'bus_number': busNumber,
      'fuel_type': fuelType,
      'dispensed_litres': dispensedLitres,
      'odometer_reading': odo,
      'rate_per_litre': rate,
      'fuel_amount': finalAmount,
      'dispensed_at': nowStr,
      'dispensed_at_ist': IstDateUtils.formatIstDateTime(now),
      'station_name': stationName,
    });
  });

  // GET /api/bunk/scanned-bills
  router.get('/scanned-bills', (Request request) async {
    final authErr = checkRole(request, ['PETROL_BUNK', 'ADMIN']);
    if (authErr != null) return authErr;
    final attendant = getCurrentUser(request)!;

    final isAdmin = attendant.role == 'ADMIN';
    final whereClause = isAdmin ? '1=1' : 'sb.bunk_user_id = :bunk_id';
    final params = isAdmin ? <String, dynamic>{} : <String, dynamic>{'bunk_id': attendant.id};

    final rows = await DB.queryRows(
      '$_scannedBillsQuery WHERE $whereClause ORDER BY sb.scanned_at DESC, sb.id DESC',
      params,
    );
    final bills = rows.map(_mapScannedBill).toList();
    return jsonResponse({'scanned_bills': bills, 'count': bills.length});
  });

  // GET /api/bunk/analytics?period=weekly|monthly|yearly&offset=0
  router.get('/analytics', (Request request) async {
    final authErr = checkRole(request, ['PETROL_BUNK', 'ADMIN']);
    if (authErr != null) return authErr;
    final attendant = getCurrentUser(request)!;

    final period = (request.url.queryParameters['period'] ?? 'monthly').toLowerCase();
    final offset = int.tryParse(request.url.queryParameters['offset'] ?? '0') ?? 0;

    final payload = await _computeBunkAnalytics(
      attendant: attendant,
      period: period,
      offset: offset,
    );
    return jsonResponse(payload);
  });

  // GET /api/bunk/reports/pdf?period=weekly|monthly|yearly&offset=0
  router.get('/reports/pdf', (Request request) async {
    final authErr = checkRole(request, ['PETROL_BUNK', 'ADMIN']);
    if (authErr != null) return authErr;
    final attendant = getCurrentUser(request)!;

    final period = (request.url.queryParameters['period'] ?? 'monthly').toLowerCase();
    final offset = int.tryParse(request.url.queryParameters['offset'] ?? '0') ?? 0;

    final payload = await _computeBunkAnalytics(
      attendant: attendant,
      period: period,
      offset: offset,
    );

    final normalizedPeriod = payload['period'].toString();
    final capPeriod = normalizedPeriod[0].toUpperCase() + normalizedPeriod.substring(1);
    final rangeLabel = payload['range_label'].toString();
    final periodLabel = '$capPeriod Report • $rangeLabel';
    final stationName = attendant.fullName.isNotEmpty ? attendant.fullName : attendant.username;

    final pdfBytes = await PdfReportService.generateBunkReportPdf(
      periodLabel: periodLabel,
      chartTitle: payload['chart_title'].toString(),
      stationName: stationName,
      generatedBy: '$stationName (${attendant.role})',
      summary: Map<String, dynamic>.from(payload['summary'] as Map),
      timeSeries: (payload['time_series'] as List).cast<Map<String, dynamic>>(),
      fuelTypeStats: (payload['fuel_type_stats'] as List).cast<Map<String, dynamic>>(),
      records: (payload['records'] as List).cast<Map<String, dynamic>>(),
    );

    final filePeriod = '${capPeriod}_${payload['start_date']}';
    return Response.ok(
      pdfBytes,
      headers: {
        'content-type': 'application/pdf',
        'content-disposition': 'attachment; filename="GMU_Fuel_Station_$filePeriod.pdf"',
      },
    );
  });

  // GET /api/bunk/history
  router.get('/history', (Request request) async {
    final authErr = checkRole(request, ['PETROL_BUNK', 'ADMIN']);
    if (authErr != null) return authErr;
    final attendant = getCurrentUser(request)!;

    final rows = await DB.queryRows(
      '$_bunkTicketQuery WHERE t.bunk_user_id = :bunk_id AND t.dispense_status = "DISPENSED" ORDER BY t.dispensed_at DESC LIMIT 50',
      {'bunk_id': attendant.id},
    );

    final list = rows.map((r) => {
      'id': int.parse(r['id'].toString()),
      'ticket_number': r['ticket_number']?.toString(),
      'bus_number': r['bus_number']?.toString() ?? '',
      'driver_name': r['driver_name']?.toString() ?? '',
      'fuel_type': r['fuel_type']?.toString() ?? 'DIESEL',
      'dispensed_litres': double.tryParse(r['dispensed_litres']?.toString() ?? '0.0') ?? 0.0,
      'dispensed_at': IstDateUtils.formatIsoUtc(r['dispensed_at']),
      'dispensed_at_ist': IstDateUtils.formatIstDateTime(r['dispensed_at']),
    }).toList();

    return jsonResponse({'history': list, 'count': list.length});
  });

  return router;
}
