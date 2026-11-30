import 'dart:convert';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../db.dart';
import '../middleware/auth_middleware.dart';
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

Router bunkRoutes() {
  final router = Router();

  // GET /api/bunk/verify-ticket/<token>
  router.get('/verify-ticket/<token>', (Request request, String token) async {
    final authErr = checkRole(request, ['PETROL_BUNK', 'ADMIN']);
    if (authErr != null) return authErr;

    final trimmedToken = token.trim();
    if (trimmedToken.isEmpty) {
      return errorResponse('QR token is required.', statusCode: 400);
    }

    final row = await DB.queryOne('$_bunkTicketQuery WHERE t.qr_token = :token', {'token': trimmedToken});
    if (row == null) {
      return errorResponse('Invalid or unrecognized QR token.', statusCode: 404);
    }

    final status = row['status']?.toString() ?? '';
    final ticketNumber = row['ticket_number']?.toString() ?? '';

    // Check status
    if (status == 'REJECTED') {
      final reason = row['rejection_reason'] != null ? ' Reason: ${row['rejection_reason']}' : '';
      return errorResponse('This fuel ticket has been rejected or revoked by Fleet Administration.$reason', statusCode: 403);
    }
    if (status == 'PENDING') {
      return errorResponse('This fuel ticket is currently pending Administrator approval.', statusCode: 400);
    }
    if (status != 'APPROVED' && status != 'BILL_SUBMITTED') {
      return errorResponse('Ticket status is $status; not eligible for fuel dispensing.', statusCode: 400);
    }

    // Check QR expiry (Expiry Check #1: Reject missing or expired)
    final rawExpiry = row['qr_expires_at'];
    if (rawExpiry == null) {
      return errorResponse('This fuel ticket does not have a valid QR expiration date. Verification rejected.', statusCode: 410);
    }
    DateTime? expiresAt;
    if (rawExpiry is DateTime) {
      expiresAt = rawExpiry;
    } else {
      expiresAt = IstDateUtils.parseDate(rawExpiry.toString());
    }
    if (expiresAt == null || IstDateUtils.nowUtc().isAfter(expiresAt)) {
      final formattedExp = expiresAt != null ? IstDateUtils.formatIstDateTime(expiresAt) : 'the specified deadline';
      return errorResponse('This fuel ticket QR expired on $formattedExp. Please ask the driver to request a new ticket.', statusCode: 410);
    }

    // Check if already dispensed
    final dispenseStatus = row['dispense_status']?.toString() ?? 'NOT_DISPENSED';
    if (dispenseStatus == 'DISPENSED') {
      final dispTime = IstDateUtils.formatIstDateTime(row['dispensed_at']);
      final bunkStation = row['bunk_name'] ?? 'Authorized Station';
      return errorResponse('This QR code was already fulfilled on $dispTime by $bunkStation. Duplicate use is prohibited.', statusCode: 409);
    }

    final requestedLitres = double.tryParse(row['requested_litres']?.toString() ?? '0.0') ?? 0.0;

    return jsonResponse({
      'valid': true,
      'ticket': {
        'id': row['id'],
        'ticket_number': ticketNumber,
        'bus_number': row['bus_number'] ?? '',
        'bus_registration': row['registration_number'] ?? '',
        'fuel_type': row['fuel_type'] ?? 'DIESEL',
        'driver_name': row['driver_name'] ?? 'Driver',
        'driver_phone': row['driver_phone'] ?? '',
        'requested_litres': requestedLitres,
        'approved_litres': requestedLitres,
        'odometer_reading': double.tryParse(row['odometer_reading']?.toString() ?? '0.0') ?? 0.0,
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

    final dispensedLitres = double.tryParse(data['dispensed_litres']?.toString() ?? '') ?? 0.0;
    if (dispensedLitres <= 0) {
      return errorResponse('Dispensed diesel quantity must be greater than 0 litres.', statusCode: 400);
    }

    // Query ticket
    final row = await DB.queryOne('$_bunkTicketQuery WHERE t.qr_token = :token', {'token': token});
    if (row == null) {
      return errorResponse('Invalid or unrecognized QR token.', statusCode: 404);
    }

    final ticketId = int.parse(row['id'].toString());
    final status = row['status']?.toString() ?? '';
    final ticketNumber = row['ticket_number']?.toString() ?? '';
    final requestedLitres = double.tryParse(row['requested_litres']?.toString() ?? '0.0') ?? 0.0;
    final busNumber = row['bus_number']?.toString() ?? '';

    // Check status
    if (status != 'APPROVED') {
      return errorResponse('Ticket status is $status; cannot confirm fuel dispensing.', statusCode: 400);
    }

    // Check QR expiry (Expiry Check #2: Reject missing or expired)
    final rawExpiry = row['qr_expires_at'];
    if (rawExpiry == null) {
      return errorResponse('Cannot dispense: This fuel ticket does not have a valid QR expiration date.', statusCode: 410);
    }
    DateTime? expiresAt;
    if (rawExpiry is DateTime) {
      expiresAt = rawExpiry;
    } else {
      expiresAt = IstDateUtils.parseDate(rawExpiry.toString());
    }
    if (expiresAt == null || IstDateUtils.nowUtc().isAfter(expiresAt)) {
      final formattedExp = expiresAt != null ? IstDateUtils.formatIstDateTime(expiresAt) : 'the specified deadline';
      return errorResponse('Cannot dispense: This fuel ticket QR code expired on $formattedExp.', statusCode: 410);
    }

    // Check if already dispensed
    final dispenseStatus = row['dispense_status']?.toString() ?? 'NOT_DISPENSED';
    if (dispenseStatus == 'DISPENSED') {
      final dispTime = IstDateUtils.formatIstDateTime(row['dispensed_at']);
      final bunkStation = row['bunk_name'] ?? 'Authorized Station';
      return errorResponse('This QR code was already fulfilled on $dispTime by $bunkStation. Duplicate confirmation is rejected.', statusCode: 409);
    }

    // Check quantity clamping: cannot exceed approved limit
    if (dispensedLitres > requestedLitres) {
      return errorResponse(
        'Dispensed quantity ($dispensedLitres L) exceeds maximum approved limit ($requestedLitres L).',
        statusCode: 400,
      );
    }

    final now = IstDateUtils.nowUtc();
    final nowStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

    // Atomic conditional update to prevent concurrent duplicate confirmation
    // Requires exact match on token, APPROVED status, NOT_DISPENSED status, non-null and unexpired QR
    final affected = await DB.execute(
      'UPDATE fuel_tickets '
      'SET dispense_status = "DISPENSED", '
      '    dispensed_litres = :litres, '
      '    bunk_user_id = :bunk_uid, '
      '    dispensed_at = :now, '
      '    updated_at = :now '
      'WHERE qr_token = :token '
      '  AND status = "APPROVED" '
      '  AND dispense_status = "NOT_DISPENSED" '
      '  AND qr_expires_at IS NOT NULL '
      '  AND qr_expires_at >= :now',
      {
        'litres': dispensedLitres,
        'bunk_uid': attendant.id,
        'now': nowStr,
        'token': token,
      },
    );

    // Strict atomic check: exactly one row must be affected
    if (affected.affectedRows != BigInt.from(1)) {
      return errorResponse('Dispense confirmation failed: The ticket was already fulfilled, expired, or modified concurrently.', statusCode: 409);
    }

    // Audit trail
    await AuthHelpers.logAuditAction(
      userId: attendant.id,
      userRole: attendant.role,
      action: 'BUNK_FUEL_DISPENSED',
      entityType: 'FUEL_TICKET',
      entityId: ticketId,
      details: "Station '${attendant.fullName}' (User #${attendant.id}) confirmed dispensing ${dispensedLitres}L of DIESEL for Ticket $ticketNumber (Bus #$busNumber).",
    );

    return jsonResponse({
      'message': 'Diesel dispensing successfully recorded.',
      'ticket_number': ticketNumber,
      'bus_number': busNumber,
      'dispensed_litres': dispensedLitres,
      'dispensed_at': nowStr,
      'dispensed_at_ist': IstDateUtils.formatIstDateTime(now),
      'station_name': attendant.fullName,
    });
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
