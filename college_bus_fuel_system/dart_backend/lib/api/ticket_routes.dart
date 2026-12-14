import 'dart:convert';
import 'dart:math';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../db.dart';
import '../middleware/auth_middleware.dart';
import '../models/ticket_model.dart';
import '../utils/auth_helpers.dart';
import '../utils/date_utils.dart';
import '../utils/response_utils.dart';

const _ticketBaseQuery = '''
SELECT t.*, 
       u.full_name as driver_name, u.username as driver_username,
       b.bus_number, b.registration_number, b.fuel_tank_capacity, b.bus_route,
       r.full_name as reviewer_name,
       bunk.full_name as bunk_name,
       (t.is_scanned = 1 OR t.dispense_status = 'DISPENSED' OR sb.id IS NOT NULL) as effective_is_scanned,
       COALESCE(t.scanned_at, sb.scanned_at, t.dispensed_at) as effective_scanned_at
FROM fuel_tickets t
LEFT JOIN users u ON t.driver_id = u.id
LEFT JOIN buses b ON t.bus_id = b.id
LEFT JOIN users r ON t.reviewed_by = r.id
LEFT JOIN users bunk ON t.bunk_user_id = bunk.id
LEFT JOIN bunk_scanned_bills sb ON sb.ticket_id = t.id
''';

bool _isActiveQrTicket(TicketModel t, DateTime nowUtc) {
  if (t.status.toUpperCase() != 'APPROVED') return false;
  if ((t.qrToken ?? '').trim().isEmpty) return false;
  if (t.dispenseStatus.toUpperCase() == 'DISPENSED') return false;
  final expUtc = t.effectiveQrExpiresAt;
  if (expUtc == null) return true;
  return nowUtc.isBefore(expUtc);
}

Future<TicketModel?> _findActiveBlockingTicket(int driverId, {int? excludeTicketId}) async {
  final rows = await DB.queryRows(
    '$_ticketBaseQuery WHERE t.driver_id = :did ORDER BY t.created_at DESC, t.id DESC',
    {'did': driverId},
  );
  final nowUtc = IstDateUtils.nowUtc();
  for (final row in rows) {
    final t = TicketModel.fromMap(row);
    if (excludeTicketId != null && t.id == excludeTicketId) continue;
    if (t.status.toUpperCase() == 'PENDING' || _isActiveQrTicket(t, nowUtc)) {
      return t;
    }
  }
  return null;
}

Router ticketRoutes() {
  final router = Router();

  // POST /api/tickets (Driver raises ticket)
  router.post('/', (Request request) async {
    final authErr = checkRole(request, ['DRIVER']);
    if (authErr != null) return authErr;
    final driver = getCurrentUser(request)!;

    final existingActive = await _findActiveBlockingTicket(driver.id);
    if (existingActive != null) {
      if (existingActive.status.toUpperCase() == 'APPROVED') {
        return errorResponse(
          'You already have an active QR code for Ticket ${existingActive.ticketNumber}. Please use your existing QR code at the petrol bunk until the fuel transaction is completed before raising a new fuel ticket.',
          statusCode: 409,
        );
      }
      return errorResponse(
        'You already have a pending fuel ticket (${existingActive.ticketNumber}) awaiting Administrator approval. Only one active fuel ticket is allowed until the current process is completed.',
        statusCode: 409,
      );
    }

    final body = await request.readAsString();
    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {}

    // 1. Bus resolution
    Map<String, dynamic>? bus;
    final busIdParam = data['bus_id'];
    if (busIdParam != null) {
      bus = await DB.queryOne('SELECT * FROM buses WHERE id = :id', {'id': int.tryParse(busIdParam.toString()) ?? 0});
      if (bus == null) {
        return errorResponse('Bus with ID $busIdParam not found.', statusCode: 404);
      }
    } else {
      bus = await DB.queryOne("SELECT * FROM buses WHERE assigned_driver_id = :id AND status = 'ACTIVE'", {'id': driver.id});
      if (bus == null) {
        return errorResponse('No active bus is currently assigned to your driver account.', statusCode: 400);
      }
    }

    final busId = int.parse(bus['id'].toString());
    final busNumber = bus['bus_number']?.toString() ?? '';
    final busFuelType = (bus['fuel_type']?.toString() ?? 'DIESEL').trim().toUpperCase();
    final tankCapacity = double.tryParse(bus['fuel_tank_capacity']?.toString() ?? '200.0') ?? 200.0;
    final currentOdo = double.tryParse(bus['current_odometer']?.toString() ?? '0.0') ?? 0.0;

    // 2. Fuel type validation
    final submittedFuelType = (data['fuel_type']?.toString() ?? busFuelType).trim().toUpperCase();
    if (submittedFuelType != busFuelType) {
      return errorResponse("Incompatible fuel type '$submittedFuelType'. Bus #$busNumber requires $busFuelType.", statusCode: 400);
    }

    // 3. Fuel quantity validation
    final requestedLitres = double.tryParse(data['requested_litres']?.toString() ?? '0') ?? 0.0;
    if (requestedLitres <= 0) {
      return errorResponse('Requested fuel quantity must be greater than 0 litres.', statusCode: 400);
    }
    if (requestedLitres > tankCapacity) {
      return errorResponse('Requested quantity (${requestedLitres}L) exceeds fuel tank capacity of Bus #$busNumber (${tankCapacity}L).', statusCode: 400);
    }

    // 4. Reason (optional)
    final reason = data['reason']?.toString().trim() ?? '';

    // 5. Odometer reading validation
    final odometer = double.tryParse(data['odometer_reading']?.toString() ?? currentOdo.toString()) ?? currentOdo;
    if (odometer < 0) {
      return errorResponse('Odometer reading cannot be negative.', statusCode: 400);
    }

    // 6. Generate institutional ticket number: TK-YYYY-XXXXXX
    final rng = Random();
    final hexCode = List.generate(6, (_) => rng.nextInt(16).toRadixString(16)).join().toUpperCase();
    final ticketNum = 'TK-${IstDateUtils.nowIst().year}-$hexCode';

    final now = IstDateUtils.nowUtc();
    final nowStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

    await DB.execute(
      'INSERT INTO fuel_tickets (ticket_number, driver_id, bus_id, fuel_type, requested_litres, reason, odometer_reading, status, created_at, updated_at) '
      'VALUES (:tn, :did, :bid, :ft, :rl, :r, :odo, :st, :ca, :ua)',
      {
        'tn': ticketNum,
        'did': driver.id,
        'bid': busId,
        'ft': submittedFuelType,
        'rl': requestedLitres,
        'r': reason,
        'odo': odometer,
        'st': 'PENDING',
        'ca': nowStr,
        'ua': nowStr,
      },
    );

    final inserted = await DB.queryOne('$_ticketBaseQuery WHERE t.ticket_number = :tn', {'tn': ticketNum});
    final ticketModel = TicketModel.fromMap(inserted!);

    await AuthHelpers.logAuditAction(
      userId: driver.id,
      userRole: driver.role,
      action: 'FUEL_TICKET_RAISED',
      entityType: 'FUEL_TICKET',
      entityId: ticketModel.id,
      moduleName: 'Fuel Tickets',
      busRoute: ticketModel.busRoute,
      previousState: null,
      newState: {'ticket_number': ticketNum, 'status': 'PENDING', 'requested_litres': requestedLitres},
      details: 'Driver ${driver.fullName} raised fuel ticket $ticketNum for Bus #$busNumber (${requestedLitres}L $submittedFuelType).',
    );

    return jsonResponse({
      'message': 'Fuel ticket $ticketNum raised successfully and submitted to Administrator for approval.',
      'ticket': ticketModel.toDict(),
    }, statusCode: 201);
  });

  // GET /api/tickets/driver-status
  router.get('/driver-status', (Request request) async {
    final authErr = checkRole(request, ['DRIVER']);
    if (authErr != null) return authErr;
    final driver = getCurrentUser(request)!;

    final rows = await DB.queryRows('$_ticketBaseQuery WHERE t.driver_id = :did ORDER BY t.created_at DESC, t.id DESC', {'did': driver.id});
    final all = rows.map((r) => TicketModel.fromMap(r)).toList();
    final nowUtc = IstDateUtils.nowUtc();

    final approved = all.where((t) => _isActiveQrTicket(t, nowUtc)).toList();
    final pending = all.where((t) => t.status == 'PENDING').toList();
    final rejected = all.where((t) => t.status == 'REJECTED').toList();
    final latestRejected = rejected.isNotEmpty ? rejected.first : null;
    final activeBlocking = approved.isNotEmpty ? approved.first : (pending.isNotEmpty ? pending.first : null);

    return jsonResponse({
      'can_submit_bill': approved.isNotEmpty,
      'can_raise_ticket': activeBlocking == null,
      'has_active_qr': approved.isNotEmpty,
      'has_approved': approved.isNotEmpty,
      'has_pending': pending.isNotEmpty,
      'has_rejected': rejected.isNotEmpty,
      'active_ticket': activeBlocking?.toDict(),
      'approved_tickets': approved.map((t) => t.toDict()).toList(),
      'pending_tickets': pending.map((t) => t.toDict()).toList(),
      'latest_rejected': latestRejected?.toDict(),
      'latest_rejected_reason': latestRejected?.rejectionReason,
    });
  });

  // GET /api/tickets
  router.get('/', (Request request) async {
    final authErr = checkRole(request, ['ADMIN', 'DRIVER']);
    if (authErr != null) return authErr;
    final user = getCurrentUser(request)!;

    String whereClause = '1=1';
    final params = <String, dynamic>{};

    if (user.role == 'DRIVER') {
      whereClause += ' AND t.driver_id = :did';
      params['did'] = user.id;
    } else {
      final driverId = request.url.queryParameters['driver_id'];
      if (driverId != null && driverId.isNotEmpty) {
        whereClause += ' AND t.driver_id = :did';
        params['did'] = int.tryParse(driverId) ?? 0;
      }
      final busId = request.url.queryParameters['bus_id'];
      if (busId != null && busId.isNotEmpty) {
        whereClause += ' AND t.bus_id = :bid';
        params['bid'] = int.tryParse(busId) ?? 0;
      }
    }

    final statusParam = request.url.queryParameters['status'];
    if (statusParam != null && statusParam.trim().isNotEmpty) {
      final statuses = statusParam
          .split(',')
          .map((s) => s.trim().toUpperCase())
          .where((s) => RegExp(r'^[A-Z0-9_]+$').hasMatch(s))
          .toList();
      if (statuses.length == 1) {
        whereClause += ' AND t.status = :st';
        params['st'] = statuses.first;
      } else if (statuses.isNotEmpty) {
        final stList = statuses.map((s) => "'$s'").join(',');
        whereClause += ' AND t.status IN ($stList)';
      }
    }

    final rows = await DB.queryRows('$_ticketBaseQuery WHERE $whereClause ORDER BY t.created_at DESC', params);
    final tickets = rows.map((r) => TicketModel.fromMap(r).toDict()).toList();
    return jsonResponse({'tickets': tickets});
  });

  // GET /api/tickets/<id>
  router.get('/<id|[0-9]+>', (Request request, String id) async {
    final authErr = checkRole(request, ['ADMIN', 'DRIVER']);
    if (authErr != null) return authErr;
    final user = getCurrentUser(request)!;

    final row = await DB.queryOne('$_ticketBaseQuery WHERE t.id = :id', {'id': int.tryParse(id) ?? 0});
    if (row == null) {
      return errorResponse('Fuel ticket not found', statusCode: 404);
    }

    final ticket = TicketModel.fromMap(row);
    if (user.role == 'DRIVER' && ticket.driverId != user.id) {
      return errorResponse('Forbidden: You cannot view tickets submitted by other drivers.', statusCode: 403);
    }

    return jsonResponse({'ticket': ticket.toDict()});
  });

  // POST /api/tickets/<id>/approve (ADMIN ONLY)
  router.post('/<id|[0-9]+>/approve', (Request request, String id) async {
    final user = getCurrentUser(request);
    if (user == null) {
      return errorResponse('Authentication required. Please log in.', statusCode: 401);
    }

    if (user.role != 'ADMIN') {
      return errorResponse(
        "Forbidden: Administrator role required to approve fuel tickets. Currently authenticated as '${user.fullName}' (${user.role}).",
        statusCode: 403,
      );
    }

    final ticketId = int.tryParse(id) ?? 0;
    final row = await DB.queryOne('$_ticketBaseQuery WHERE t.id = :id', {'id': ticketId});
    if (row == null) {
      return errorResponse('Fuel ticket not found.', statusCode: 404);
    }

    final ticket = TicketModel.fromMap(row);
    if (ticket.status != 'PENDING') {
      return errorResponse('Ticket cannot be approved because its current status is ${ticket.status}.', statusCode: 400);
    }

    final existingActive = await _findActiveBlockingTicket(ticket.driverId, excludeTicketId: ticketId);
    if (existingActive != null && existingActive.status.toUpperCase() == 'APPROVED') {
      return errorResponse(
        'Driver already has an active QR code (${existingActive.ticketNumber}). It must be scanned and completed at the petrol bunk before another QR code can be generated.',
        statusCode: 409,
      );
    }

    final now = IstDateUtils.nowUtc();
    final nowStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

    // Generate 32 cryptographically secure random bytes (64 hexadecimal characters)
    final rand = Random.secure();
    final bytes = List<int>.generate(32, (_) => rand.nextInt(256));
    final tokenHex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final qrToken = 'QTK-${now.year}-$tokenHex';

    // 48 hours validity window
    final qrExpiresAt = now.add(const Duration(hours: 48));
    final qrExpiresAtStr = '${qrExpiresAt.year}-${qrExpiresAt.month.toString().padLeft(2, '0')}-${qrExpiresAt.day.toString().padLeft(2, '0')} '
        '${qrExpiresAt.hour.toString().padLeft(2, '0')}:${qrExpiresAt.minute.toString().padLeft(2, '0')}:${qrExpiresAt.second.toString().padLeft(2, '0')}';

    await DB.execute(
      "UPDATE fuel_tickets SET "
      "status = 'APPROVED', "
      "reviewed_by = :uid, "
      "reviewed_at = :ra, "
      "updated_at = :ua, "
      "rejection_reason = NULL, "
      "qr_token = :qr, "
      "qr_expires_at = :qre, "
      "dispense_status = 'NOT_DISPENSED' "
      "WHERE id = :id",
      {
        'uid': user.id,
        'ra': nowStr,
        'ua': nowStr,
        'qr': qrToken,
        'qre': qrExpiresAtStr,
        'id': ticketId,
      },
    );

    final updatedRow = await DB.queryOne('$_ticketBaseQuery WHERE t.id = :id', {'id': ticketId});
    final updatedTicket = TicketModel.fromMap(updatedRow!);

    await AuthHelpers.logAuditAction(
      userId: user.id,
      userRole: user.role,
      action: 'FUEL_TICKET_APPROVED',
      entityType: 'FUEL_TICKET',
      entityId: ticketId,
      moduleName: 'Fuel Tickets',
      busRoute: updatedTicket.busRoute,
      previousState: {'status': ticket.status},
      newState: {'status': 'APPROVED', 'qr_active': true},
      details: "Administrator ${user.fullName} approved fuel ticket ${ticket.ticketNumber} for ${ticket.requestedLitres}L (Bus #${ticket.busNumber}).",
    );

    return jsonResponse({
      'message': 'Fuel ticket ${ticket.ticketNumber} successfully approved.',
      'ticket': updatedTicket.toDict(),
    });
  });

  // POST /api/tickets/<id>/reject (ADMIN ONLY)
  router.post('/<id|[0-9]+>/reject', (Request request, String id) async {
    final user = getCurrentUser(request);
    if (user == null) {
      return errorResponse('Authentication required. Please log in.', statusCode: 401);
    }

    if (user.role != 'ADMIN') {
      return errorResponse(
        "Forbidden: Administrator role required to reject fuel tickets. Currently authenticated as '${user.fullName}' (${user.role}).",
        statusCode: 403,
      );
    }

    final ticketId = int.tryParse(id) ?? 0;
    final row = await DB.queryOne('$_ticketBaseQuery WHERE t.id = :id', {'id': ticketId});
    if (row == null) {
      return errorResponse('Fuel ticket not found.', statusCode: 404);
    }

    final ticket = TicketModel.fromMap(row);
    if (ticket.status != 'PENDING') {
      return errorResponse('Ticket cannot be rejected because its current status is ${ticket.status}.', statusCode: 400);
    }

    final body = await request.readAsString();
    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {}

    final rejectionReason = data['rejection_reason']?.toString().trim() ?? '';
    if (rejectionReason.isEmpty) {
      return errorResponse('A rejection reason is required to reject a fuel ticket.', statusCode: 400);
    }

    final now = IstDateUtils.nowUtc();
    final nowStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

    await DB.execute(
      "UPDATE fuel_tickets SET status = 'REJECTED', reviewed_by = :uid, reviewed_at = :ra, updated_at = :ua, rejection_reason = :rr WHERE id = :id",
      {
        'uid': user.id,
        'ra': nowStr,
        'ua': nowStr,
        'rr': rejectionReason,
        'id': ticketId,
      },
    );

    final updatedRow = await DB.queryOne('$_ticketBaseQuery WHERE t.id = :id', {'id': ticketId});
    final updatedTicket = TicketModel.fromMap(updatedRow!);

    await AuthHelpers.logAuditAction(
      userId: user.id,
      userRole: user.role,
      action: 'FUEL_TICKET_REJECTED',
      entityType: 'FUEL_TICKET',
      entityId: ticketId,
      moduleName: 'Fuel Tickets',
      busRoute: updatedTicket.busRoute,
      previousState: {'status': ticket.status},
      newState: {'status': 'REJECTED', 'rejection_reason': rejectionReason},
      details: "Administrator ${user.fullName} rejected fuel ticket ${ticket.ticketNumber}. Reason: $rejectionReason",
    );

    return jsonResponse({
      'message': 'Fuel ticket ${ticket.ticketNumber} has been rejected.',
      'ticket': updatedTicket.toDict(),
    });
  });

  return router;
}
