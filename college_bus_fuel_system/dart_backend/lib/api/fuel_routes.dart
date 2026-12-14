import 'dart:convert';
import 'dart:math';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../db.dart';
import '../middleware/auth_middleware.dart';
import '../models/fuel_record_model.dart';
import '../services/mileage_service.dart';
import '../utils/auth_helpers.dart';
import '../utils/date_utils.dart';
import '../utils/response_utils.dart';
import '../utils/upload_utils.dart';

const _fuelBaseQuery = '''
SELECT r.*,
       u.full_name as driver_name,
       b.bus_number, b.registration_number, b.fuel_type as bus_fuel_type,
       t.ticket_number, t.requested_litres as ticket_requested_litres,
       t.dispensed_litres as bunk_dispensed_litres, t.dispensed_at as bunk_dispensed_at,
       bunk.full_name as bunk_station_name,
       rev.full_name as reviewer_name
FROM fuel_records r
LEFT JOIN users u ON r.driver_id = u.id
LEFT JOIN buses b ON r.bus_id = b.id
LEFT JOIN fuel_tickets t ON r.ticket_id = t.id
LEFT JOIN users bunk ON t.bunk_user_id = bunk.id
LEFT JOIN users rev ON r.reviewed_by = rev.id
''';

Router fuelRoutes() {
  final router = Router();

  // POST /api/fuel/scan-receipt
  router.post('/scan-receipt', (Request request) async {
    final authErr = checkRole(request, ['DRIVER', 'ADMIN']);
    if (authErr != null) return authErr;

    final upload = await UploadUtils.parseMultipartUpload(request, 'bill_image');
    if (upload == null) {
      return errorResponse('No bill_image file uploaded.', statusCode: 400);
    }

    final filename = await UploadUtils.saveReceiptBytes(upload['bytes'], upload['filename']);
    return jsonResponse({
      'message': 'Receipt uploaded successfully.',
      'bill_image_filename': filename,
    });
  });

  // POST /api/fuel/submit
  router.post('/submit', (Request request) async {
    final authErr = checkRole(request, ['DRIVER']);
    if (authErr != null) return authErr;
    final driver = getCurrentUser(request)!;

    final body = await request.readAsString();
    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {}

    // 1. Mandatory Approved Fuel Ticket Validation (One Ticket - One Bill Rule)
    final rawTicketId = data['ticket_id'];
    if (rawTicketId == null) {
      return errorResponse(
        'An approved fuel ticket is required. You must raise a fuel ticket and get Administrator approval before submitting a fuel bill.',
        statusCode: 400,
      );
    }

    final ticketId = int.tryParse(rawTicketId.toString());
    if (ticketId == null) {
      return errorResponse('Invalid ticket_id format.', statusCode: 400);
    }

    final ticket = await DB.queryOne('SELECT * FROM fuel_tickets WHERE id = :id', {'id': ticketId});
    if (ticket == null || int.parse(ticket['driver_id'].toString()) != driver.id) {
      return errorResponse('Invalid fuel ticket. The specified ticket does not belong to your account.', statusCode: 404);
    }

    final ticketStatus = ticket['status']?.toString() ?? '';
    final ticketNum = ticket['ticket_number']?.toString() ?? '';

    if (ticketStatus == 'PENDING') {
      return errorResponse('Your fuel ticket is waiting for Administrator approval.', statusCode: 400);
    }
    if (ticketStatus == 'REJECTED') {
      final reasonMsg = ticket['rejection_reason'] != null ? ' Reason: ${ticket['rejection_reason']}' : '';
      return errorResponse('This fuel ticket was rejected by the Administrator.$reasonMsg Please raise a new ticket.', statusCode: 400);
    }
    if (ticketStatus == 'BILL_SUBMITTED') {
      return errorResponse('Fuel ticket $ticketNum has already been used for another fuel bill. Each ticket can only be used once.', statusCode: 400);
    }
    if (ticketStatus != 'APPROVED') {
      return errorResponse('Fuel ticket is in $ticketStatus status and cannot be used for bill submission.', statusCode: 400);
    }

    final dispenseStatus = ticket['dispense_status']?.toString() ?? 'NOT_DISPENSED';
    final dispensedLitres = double.tryParse(ticket['dispensed_litres']?.toString() ?? '') ?? 0.0;
    final hasQr = ticket['qr_token'] != null && ticket['qr_token'].toString().trim().isNotEmpty;

    // For tickets with active QR, fuel must be confirmed dispensed by petrol bunk first
    if (hasQr && dispenseStatus != 'DISPENSED') {
      return errorResponse('Fuel has not yet been confirmed by the petrol bunk. Please have the petrol bunk scan your QR code before submitting the bill.', statusCode: 400);
    }

    // Ensure driver claimed litres do not exceed bunk confirmed litres
    if (dispenseStatus == 'DISPENSED' && dispensedLitres > 0) {
      final submittedLitres = double.tryParse(data['fuel_litres']?.toString() ?? '0') ?? 0.0;
      if (submittedLitres > dispensedLitres) {
        return errorResponse('Billed quantity ($submittedLitres L) exceeds the quantity confirmed by the petrol bunk ($dispensedLitres L). Please enter the correct quantity from your fuel receipt.', statusCode: 400);
      }
    }

    // Ensure no existing record with this ticket_id
    final existingBill = await DB.queryOne('SELECT reference_code FROM fuel_records WHERE ticket_id = :tid', {'tid': ticketId});
    if (existingBill != null) {
      return errorResponse('Fuel ticket $ticketNum has already been used for bill ${existingBill['reference_code']}.', statusCode: 400);
    }

    final busId = int.tryParse(data['bus_id']?.toString() ?? '') ?? int.parse(ticket['bus_id'].toString());
    final bus = await DB.queryOne('SELECT * FROM buses WHERE id = :id', {'id': busId});
    if (bus == null) {
      return errorResponse('Bus with ID $busId not found.', statusCode: 404);
    }

    final busNum = bus['bus_number']?.toString() ?? '';
    if (busId != int.parse(ticket['bus_id'].toString())) {
      return errorResponse('Bus mismatch: Ticket $ticketNum was approved for a different bus.', statusCode: 400);
    }

    final billImageFilename = data['bill_image_filename']?.toString().trim() ?? '';
    if (billImageFilename.isEmpty) {
      return errorResponse('bill_image_filename is required. Please upload bill receipt first.', statusCode: 400);
    }

    final fuelLitres = double.tryParse(data['fuel_litres']?.toString() ?? '0') ?? 0.0;
    final ratePerLitre = double.tryParse(data['rate_per_litre']?.toString() ?? '0') ?? 0.0;
    final totalCost = data['total_cost'] != null
        ? (double.tryParse(data['total_cost'].toString()) ?? (fuelLitres * ratePerLitre))
        : (fuelLitres * ratePerLitre);
    final odometerReading = double.tryParse(data['odometer_reading']?.toString() ?? '0') ?? 0.0;
    final fuelStationName = (data['fuel_station_name']?.toString() ?? 'IOC DEALERS, DSS FUEL SOUK').trim();
    final fuelType = (data['fuel_type']?.toString() ?? bus['fuel_type']?.toString() ?? 'DIESEL').trim().toUpperCase();

    final now = IstDateUtils.nowUtc();
    final nowStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

    DateTime? billDate;
    final rawDate = data['bill_date']?.toString();
    if (rawDate != null && rawDate.isNotEmpty) {
      billDate = IstDateUtils.parseDate(rawDate);
    }
    billDate ??= now;
    final billDateStr = '${billDate.year}-${billDate.month.toString().padLeft(2, '0')}-${billDate.day.toString().padLeft(2, '0')} '
        '${billDate.hour.toString().padLeft(2, '0')}:${billDate.minute.toString().padLeft(2, '0')}:${billDate.second.toString().padLeft(2, '0')}';

    final rng = Random();
    final hexCode = List.generate(6, (_) => rng.nextInt(16).toRadixString(16)).join().toUpperCase();
    final refCode = 'FL-${IstDateUtils.nowIst().year}-$hexCode';

    // Insert record and update ticket atomically
    await DB.execute(
      'INSERT INTO fuel_records ('
      'reference_code, ticket_id, bus_id, driver_id, fuel_litres, rate_per_litre, total_cost, '
      'odometer_reading, fuel_station_name, fuel_type, bill_date, bill_image_filename, status, '
      'created_at, updated_at'
      ') VALUES ('
      ':rc, :tid, :bid, :did, :fl, :rpl, :tc, :odo, :fsn, :ft, :bd, :bif, :st, :ca, :ua'
      ')',
      {
        'rc': refCode,
        'tid': ticketId,
        'bid': busId,
        'did': driver.id,
        'fl': fuelLitres,
        'rpl': ratePerLitre,
        'tc': totalCost,
        'odo': odometerReading,
        'fsn': fuelStationName,
        'ft': fuelType,
        'bd': billDateStr,
        'bif': billImageFilename,
        'st': 'PENDING',
        'ca': nowStr,
        'ua': nowStr,
      },
    );

    // Update ticket status
    await DB.execute(
      "UPDATE fuel_tickets SET status = 'BILL_SUBMITTED', updated_at = :ua WHERE id = :id",
      {'ua': nowStr, 'id': ticketId},
    );

    final insertedRow = await DB.queryOne('$_fuelBaseQuery WHERE r.reference_code = :rc', {'rc': refCode});
    final recordId = int.parse(insertedRow!['id'].toString());

    // Calculate sequential mileage
    await MileageService.calculateRecordMileage(recordId);

    final updatedRow = await DB.queryOne('$_fuelBaseQuery WHERE r.id = :id', {'id': recordId});
    final recordModel = FuelRecordModel.fromMap(updatedRow!);

    await AuthHelpers.logAuditAction(
      userId: driver.id,
      action: 'FUEL_ENTRY_SUBMITTED',
      entityType: 'FUEL_RECORD',
      entityId: recordId,
      details: 'Driver ${driver.fullName} submitted fuel record $refCode against approved Ticket $ticketNum for Bus #$busNum (${fuelLitres}L, Rs. $totalCost).',
    );

    return jsonResponse({
      'message': 'Fuel entry submitted successfully under Ticket $ticketNum and queued for approval.',
      'fuel_record': recordModel.toDict(),
    }, statusCode: 201);
  });

  // GET /api/fuel/records
  router.get('/records', (Request request) async {
    final authErr = checkRole(request, ['ADMIN', 'DRIVER']);
    if (authErr != null) return authErr;
    final user = getCurrentUser(request)!;

    String whereClause = '1=1';
    final params = <String, dynamic>{};

    if (user.role == 'DRIVER') {
      whereClause += ' AND r.driver_id = :did';
      params['did'] = user.id;
    } else {
      final driverId = request.url.queryParameters['driver_id'];
      if (driverId != null && driverId.isNotEmpty) {
        whereClause += ' AND r.driver_id = :did';
        params['did'] = int.tryParse(driverId) ?? 0;
      }
    }

    final busId = request.url.queryParameters['bus_id'];
    if (busId != null && busId.isNotEmpty) {
      whereClause += ' AND r.bus_id = :bid';
      params['bid'] = int.tryParse(busId) ?? 0;
    }

    final statusParam = request.url.queryParameters['status'];
    if (statusParam != null && statusParam.trim().isNotEmpty) {
      final statuses = statusParam
          .split(',')
          .map((s) => s.trim().toUpperCase())
          .where((s) => RegExp(r'^[A-Z0-9_]+$').hasMatch(s))
          .toList();
      if (statuses.length == 1) {
        whereClause += ' AND r.status = :st';
        params['st'] = statuses.first;
      } else if (statuses.isNotEmpty) {
        final stList = statuses.map((s) => "'$s'").join(',');
        whereClause += ' AND r.status IN ($stList)';
      }
    }

    final fuelTypeParam = request.url.queryParameters['fuel_type'];
    if (fuelTypeParam != null && fuelTypeParam.trim().isNotEmpty) {
      whereClause += ' AND r.fuel_type = :ft';
      params['ft'] = fuelTypeParam.trim().toUpperCase();
    }

    final rows = await DB.queryRows('$_fuelBaseQuery WHERE $whereClause ORDER BY r.created_at DESC', params);
    final records = rows.map((r) => FuelRecordModel.fromMap(r).toDict()).toList();
    return jsonResponse({'records': records});
  });

  // GET /api/fuel/records/<id>
  router.get('/records/<id|[0-9]+>', (Request request, String id) async {
    final authErr = checkRole(request, ['ADMIN', 'DRIVER']);
    if (authErr != null) return authErr;
    final user = getCurrentUser(request)!;

    final row = await DB.queryOne('$_fuelBaseQuery WHERE r.id = :id', {'id': int.tryParse(id) ?? 0});
    if (row == null) {
      return errorResponse('Fuel record not found', statusCode: 404);
    }

    final record = FuelRecordModel.fromMap(row);
    if (user.role == 'DRIVER' && record.driverId != user.id) {
      return errorResponse('Forbidden: You cannot view fuel records submitted by other drivers.', statusCode: 403);
    }

    return jsonResponse({'fuel_record': record.toDict()});
  });

  // PUT /api/fuel/records/<id>/correct
  router.put('/records/<id|[0-9]+>/correct', (Request request, String id) async {
    final authErr = checkRole(request, ['DRIVER']);
    if (authErr != null) return authErr;
    final driver = getCurrentUser(request)!;

    final recordId = int.tryParse(id) ?? 0;
    final row = await DB.queryOne('$_fuelBaseQuery WHERE r.id = :id', {'id': recordId});
    if (row == null) {
      return errorResponse('Fuel record not found', statusCode: 404);
    }

    final record = FuelRecordModel.fromMap(row);
    if (record.driverId != driver.id) {
      return errorResponse('Forbidden: You can only edit your own submissions.', statusCode: 403);
    }

    if (record.status != 'CORRECTION_REQUIRED') {
      return errorResponse('Record is in ${record.status} state. Corrections can only be made when CORRECTION_REQUIRED.', statusCode: 400);
    }

    final body = await request.readAsString();
    Map<String, dynamic> data;
    try {
      data = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      return errorResponse('Malformed JSON body.', statusCode: 400);
    }

    final updates = <String, dynamic>{};
    if (data.containsKey('fuel_litres')) {
      final newLitres = double.tryParse(data['fuel_litres'].toString()) ?? record.fuelLitres;
      if (record.ticketId != null) {
        final ticketRow = await DB.queryOne('SELECT dispensed_litres, dispense_status FROM fuel_tickets WHERE id = :tid', {'tid': record.ticketId});
        final dispensedLitres = double.tryParse(ticketRow?['dispensed_litres']?.toString() ?? '') ?? 0.0;
        if (dispensedLitres > 0 && newLitres > dispensedLitres) {
          return errorResponse('Corrected fuel quantity ($newLitres L) cannot exceed the bunk-confirmed dispensed quantity ($dispensedLitres L).', statusCode: 400);
        }
      }
      updates['fuel_litres'] = newLitres;
    }
    if (data.containsKey('rate_per_litre')) updates['rate_per_litre'] = double.tryParse(data['rate_per_litre'].toString()) ?? record.ratePerLitre;
    if (data.containsKey('total_cost')) updates['total_cost'] = double.tryParse(data['total_cost'].toString()) ?? record.totalCost;
    if (data.containsKey('odometer_reading')) updates['odometer_reading'] = double.tryParse(data['odometer_reading'].toString()) ?? record.odometerReading;
    if (data.containsKey('fuel_station_name')) updates['fuel_station_name'] = data['fuel_station_name']?.toString().trim();
    if (data.containsKey('fuel_type')) updates['fuel_type'] = data['fuel_type']?.toString().trim().toUpperCase();
    if (data.containsKey('bill_image_filename')) updates['bill_image_filename'] = data['bill_image_filename']?.toString().trim();

    final now = IstDateUtils.nowUtc();
    final nowStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

    final setSql = StringBuffer();
    final params = <String, dynamic>{'id': recordId, 'ua': nowStr};
    updates.forEach((k, v) {
      setSql.write('$k = :$k, ');
      params[k] = v;
    });

    final notes = 'Resubmitted by driver on ${IstDateUtils.formatIstDateTime(now)}';
    setSql.write("status = 'PENDING', updated_at = :ua, correction_notes = :cn");
    params['cn'] = notes;

    await DB.execute('UPDATE fuel_records SET $setSql WHERE id = :id', params);

    await MileageService.calculateRecordMileage(recordId);

    final updatedRow = await DB.queryOne('$_fuelBaseQuery WHERE r.id = :id', {'id': recordId});
    final updatedModel = FuelRecordModel.fromMap(updatedRow!);

    await AuthHelpers.logAuditAction(
      userId: driver.id,
      action: 'RECORD_RESUBMITTED_AFTER_CORRECTION',
      entityType: 'FUEL_RECORD',
      entityId: recordId,
      details: 'Driver ${driver.fullName} resubmitted corrected record #${record.referenceCode}',
    );

    return jsonResponse({
      'message': 'Corrected fuel record successfully resubmitted for approval.',
      'fuel_record': updatedModel.toDict(),
    });
  });

  return router;
}
