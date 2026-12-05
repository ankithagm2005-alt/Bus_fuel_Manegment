import 'dart:convert';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../constants/bus_routes.dart';
import '../db.dart';
import '../middleware/auth_middleware.dart';
import '../models/bus_model.dart';
import '../utils/auth_helpers.dart';
import '../utils/date_utils.dart';
import '../utils/response_utils.dart';

const _busBaseQuery = '''
SELECT b.*, u.full_name as assigned_driver_name
FROM buses b
LEFT JOIN users u ON b.assigned_driver_id = u.id
''';

DateTime? _parseUtcTimestamp(dynamic raw) {
  final parsed = IstDateUtils.parseDate(raw);
  if (parsed == null) return null;
  return parsed.isUtc
      ? parsed
      : DateTime.utc(parsed.year, parsed.month, parsed.day, parsed.hour, parsed.minute, parsed.second);
}

Future<bool> _isBusRouteDeactivated(int busId) async {
  final row = await DB.queryOne(
    'SELECT COUNT(*) AS total_cnt, SUM(CASE WHEN is_active = 1 THEN 1 ELSE 0 END) AS active_cnt '
    'FROM bus_schedules WHERE bus_id = :bid',
    {'bid': busId},
  );
  final total = int.tryParse(row?['total_cnt']?.toString() ?? '0') ?? 0;
  final active = int.tryParse(row?['active_cnt']?.toString() ?? '0') ?? 0;
  return total > 0 && active == 0;
}

Future<Map<String, dynamic>?> _buildAssignedBusRoutePayload(BusModel bus) async {
  if (await _isBusRouteDeactivated(bus.id)) {
    return null;
  }

  Map<String, dynamic>? routeRow;
  if (bus.routeId != null) {
    routeRow = await DB.queryOne(
      'SELECT * FROM bus_routes WHERE id = :rid AND is_active = 1',
      {'rid': bus.routeId},
    );
  }
  if (routeRow == null && bus.busRoute != null && bus.busRoute!.trim().isNotEmpty) {
    final norm = BusRouteCatalog.normalizeRoute(bus.busRoute) ?? bus.busRoute!.trim();
    routeRow = await DB.queryOne(
      'SELECT * FROM bus_routes WHERE LOWER(TRIM(route_name)) = LOWER(TRIM(:rn)) AND is_active = 1',
      {'rn': norm},
    );
  }
  if (routeRow == null) {
    final activeSchedRoute = await DB.queryOne('''
      SELECT br.*
      FROM bus_schedules bs
      INNER JOIN bus_routes br ON bs.route_id = br.id AND br.is_active = 1
      WHERE bs.bus_id = :bid AND bs.is_active = 1
      ORDER BY FIELD(bs.shift_period, 'MORNING', 'EVENING'), bs.shift_number ASC
      LIMIT 1
    ''', {'bid': bus.id});
    if (activeSchedRoute != null) {
      routeRow = activeSchedRoute;
    }
  }
  if (routeRow == null) return null;

  final routeId = int.parse(routeRow['id'].toString());
  final stopRows = await DB.queryRows('''
    SELECT id, stop_order, stop_name,
           TIME_FORMAT(default_arrival_time, '%H:%i:%s') AS default_time_24h,
           TIME_FORMAT(default_arrival_time, '%h:%i %p') AS default_time_formatted
    FROM route_stops
    WHERE route_id = :rid
    ORDER BY stop_order ASC
  ''', {'rid': routeId});

  final schedRows = await DB.queryRows('''
    SELECT id, shift_period, shift_number
    FROM bus_schedules
    WHERE bus_id = :bid AND route_id = :rid AND is_active = 1
    ORDER BY FIELD(shift_period, 'MORNING', 'EVENING'), shift_number ASC
  ''', {'bid': bus.id, 'rid': routeId});

  final stopShiftTimes = <int, List<Map<String, dynamic>>>{};
  final scheduleSummaries = <String>[];

  for (final sc in schedRows) {
    final schedId = int.parse(sc['id'].toString());
    final sp = sc['shift_period']?.toString() ?? 'MORNING';
    final snum = int.tryParse(sc['shift_number']?.toString() ?? '1') ?? 1;
    final shiftLabel = '${sp == 'MORNING' ? 'Morning' : 'Evening'} • Shift $snum';
    scheduleSummaries.add(shiftLabel);

    final stRows = await DB.queryRows('''
      SELECT route_stop_id,
             TIME_FORMAT(arrival_time, '%H:%i:%s') AS arrival_time_24h,
             TIME_FORMAT(arrival_time, '%h:%i %p') AS arrival_time_formatted
      FROM bus_schedule_stop_times
      WHERE schedule_id = :sid
    ''', {'sid': schedId});
    for (final st in stRows) {
      final rsid = int.tryParse(st['route_stop_id']?.toString() ?? '');
      if (rsid == null) continue;
      stopShiftTimes.putIfAbsent(rsid, () => []).add({
        'shift_label': shiftLabel,
        'arrival_time': st['arrival_time_formatted']?.toString() ?? '',
        'arrival_time_24h': st['arrival_time_24h']?.toString() ?? '',
      });
    }
  }

  final stops = <Map<String, dynamic>>[];
  for (var i = 0; i < stopRows.length; i++) {
    final sr = stopRows[i];
    final stopId = int.parse(sr['id'].toString());
    final shiftTimes = stopShiftTimes[stopId] ?? <Map<String, dynamic>>[];
    final primaryArrival = shiftTimes.isNotEmpty
        ? shiftTimes.first['arrival_time']?.toString()
        : sr['default_time_formatted']?.toString();
    final primaryArrival24h = shiftTimes.isNotEmpty
        ? shiftTimes.first['arrival_time_24h']?.toString()
        : sr['default_time_24h']?.toString();
    final isFirst = i == 0;
    final isLast = i == stopRows.length - 1;

    stops.add({
      'route_stop_id': stopId,
      'stop_order': int.parse(sr['stop_order'].toString()),
      'stop_name': sr['stop_name']?.toString() ?? '',
      'scheduled_arrival': (primaryArrival != null && primaryArrival.isNotEmpty) ? primaryArrival : null,
      'scheduled_arrival_24h': (primaryArrival24h != null && primaryArrival24h.isNotEmpty) ? primaryArrival24h : null,
      'shift_times': shiftTimes,
      'is_start': isFirst,
      'is_end': isLast,
      'is_pickup_stop': !isFirst && !isLast,
    });
  }

  return {
    'bus_id': bus.id,
    'bus_number': bus.busNumber,
    'registration_number': bus.registrationNumber,
    'model_name': bus.modelName ?? 'Campus Bus',
    'route_id': routeId,
    'route_name': routeRow['route_name']?.toString() ?? '',
    'direction': routeRow['direction']?.toString() ?? 'GMIT Campus Route',
    'start_stop': stops.isNotEmpty ? stops.first['stop_name'] : null,
    'end_stop': stops.isNotEmpty ? stops.last['stop_name'] : null,
    'total_stops': stops.length,
    'schedule_summaries': scheduleSummaries,
    'stops': stops,
  };
}

Future<void> _syncBusSchedulesToRoute(int busId, int newRouteId) async {
  final existingSchedules = await DB.queryRows(
    'SELECT id, route_id, shift_period, shift_number FROM bus_schedules WHERE bus_id = :bid',
    {'bid': busId},
  );
  if (existingSchedules.isEmpty) return;

  final targetStops = await DB.queryRows('''
    SELECT id, stop_order, TIME_FORMAT(default_arrival_time, '%H:%i:%s') AS default_time_24h
    FROM route_stops
    WHERE route_id = :rid
    ORDER BY stop_order ASC
  ''', {'rid': newRouteId});
  if (targetStops.isEmpty) return;

  for (final sc in existingSchedules) {
    final schedId = int.parse(sc['id'].toString());
    final oldRid = int.tryParse(sc['route_id']?.toString() ?? '');
    if (oldRid == newRouteId) continue;

    final sp = (sc['shift_period']?.toString() ?? 'MORNING').toUpperCase();
    final snum = int.tryParse(sc['shift_number']?.toString() ?? '1') ?? 1;

    await DB.execute(
      'UPDATE bus_schedules SET route_id = :rid WHERE id = :id',
      {'rid': newRouteId, 'id': schedId},
    );
    await DB.execute(
      'DELETE FROM bus_schedule_stop_times WHERE schedule_id = :id',
      {'id': schedId},
    );

    final baseMinutes = sp == 'EVENING' ? (16 * 60 + (snum - 1) * 45) : (7 * 60 + (snum - 1) * 45);
    for (var i = 0; i < targetStops.length; i++) {
      final stop = targetStops[i];
      final stopId = int.parse(stop['id'].toString());
      String? arrivalSql = (sp == 'MORNING' && snum == 1) ? stop['default_time_24h']?.toString() : null;
      if (arrivalSql == null || arrivalSql.isEmpty) {
        final totalMins = baseMinutes + i * 3;
        final hh = (totalMins ~/ 60).clamp(0, 23).toString().padLeft(2, '0');
        final mm = (totalMins % 60).toString().padLeft(2, '0');
        arrivalSql = '$hh:$mm:00';
      }
      await DB.execute(
        'INSERT INTO bus_schedule_stop_times (schedule_id, route_stop_id, arrival_time) VALUES (:scid, :rsid, :at)',
        {'scid': schedId, 'rsid': stopId, 'at': arrivalSql},
      );
    }
  }
}

Router busRoutes() {
  final router = Router();

  // GET /api/buses/routes — Canonical active bus routes with complete ordered stops
  router.get('/routes', (Request request) async {
    final authErr = checkRole(request, ['ADMIN', 'DRIVER', 'PETROL_BUNK']);
    if (authErr != null) return authErr;

    final routeRows = await DB.queryRows('SELECT * FROM bus_routes WHERE is_active = 1 ORDER BY id ASC');
    final stopRows = await DB.queryRows('''
      SELECT id, route_id, stop_order, stop_name,
             TIME_FORMAT(default_arrival_time, '%H:%i') AS default_time_24h,
             TIME_FORMAT(default_arrival_time, '%h:%i %p') AS default_time_formatted
      FROM route_stops
      ORDER BY route_id ASC, stop_order ASC
    ''');

    final stopsByRoute = <int, List<Map<String, dynamic>>>{};
    for (final s in stopRows) {
      final rid = int.parse(s['route_id'].toString());
      stopsByRoute.putIfAbsent(rid, () => []).add({
        'id': int.parse(s['id'].toString()),
        'stop_order': int.parse(s['stop_order'].toString()),
        'stop_name': s['stop_name']?.toString() ?? '',
        'default_time_24h': s['default_time_24h']?.toString(),
        'default_time_formatted': s['default_time_formatted']?.toString(),
      });
    }

    final routes = routeRows.map((r) {
      final rid = int.parse(r['id'].toString());
      final stops = stopsByRoute[rid] ?? <Map<String, dynamic>>[];
      return {
        'id': rid,
        'route_name': r['route_name']?.toString() ?? '',
        'direction': r['direction']?.toString() ?? 'GMIT Campus Route',
        'start_stop': stops.isNotEmpty ? stops.first['stop_name'] : null,
        'end_stop': stops.isNotEmpty ? stops.last['stop_name'] : null,
        'stops_summary': stops.map((s) => s['stop_name']).join(' → '),
        'stops': stops,
      };
    }).toList();

    return jsonResponse({'routes': routes});
  });

  // GET /api/buses
  router.get('/', (Request request) async {
    final authErr = checkRole(request, ['ADMIN', 'DRIVER', 'PETROL_BUNK']);
    if (authErr != null) return authErr;

    final rows = await DB.queryRows('$_busBaseQuery ORDER BY b.bus_number ASC');
    final buses = rows.map((r) => BusModel.fromMap(r).toDict()).toList();
    return jsonResponse({'buses': buses});
  });

  // GET /api/buses/my-assigned
  router.get('/my-assigned', (Request request) async {
    final authErr = checkRole(request, ['DRIVER']);
    if (authErr != null) return authErr;
    final driver = getCurrentUser(request)!;

    final row = await DB.queryOne("$_busBaseQuery WHERE b.assigned_driver_id = :did AND b.status = 'ACTIVE'", {'did': driver.id});
    if (row == null) {
      return jsonResponse({'bus': null, 'message': 'No active bus currently assigned to your profile.'});
    }

    final bus = BusModel.fromMap(row);
    final busDict = bus.toDict();

    // Sync latest completed dispense odometer for Assigned Bus Information
    double effectiveCurrentOdo = bus.currentOdometer;
    final busUpdatedUtc = _parseUtcTimestamp(bus.updatedAt);

    final latestDispensed = await DB.queryOne(
      "SELECT odometer_reading, COALESCE(dispensed_at, updated_at, created_at) as completed_at "
      "FROM fuel_tickets "
      "WHERE bus_id = :bid AND dispense_status = 'DISPENSED' AND odometer_reading > 0 "
      "ORDER BY COALESCE(dispensed_at, updated_at, created_at) DESC, id DESC LIMIT 1",
      {'bid': bus.id},
    );
    if (latestDispensed != null) {
      final dispOdo = double.tryParse(latestDispensed['odometer_reading']?.toString() ?? '0') ?? 0.0;
      final dispTime = _parseUtcTimestamp(latestDispensed['completed_at']);
      if (dispOdo > 0 && (effectiveCurrentOdo <= 0 || (dispTime != null && (busUpdatedUtc == null || dispTime.isAfter(busUpdatedUtc))))) {
        effectiveCurrentOdo = dispOdo;
      }
    }
    busDict['current_odometer'] = effectiveCurrentOdo;

    // Provide previously entered odometer reading from latest ticket (or current bus odometer)
    double previousOdo = effectiveCurrentOdo;
    final latestTicket = await DB.queryOne(
      'SELECT odometer_reading, created_at FROM fuel_tickets '
      'WHERE bus_id = :bid AND odometer_reading > 0 '
      'ORDER BY created_at DESC, id DESC LIMIT 1',
      {'bid': bus.id},
    );
    if (latestTicket != null) {
      final lastTicketOdo = double.tryParse(latestTicket['odometer_reading']?.toString() ?? '0') ?? 0.0;
      final ticketCreatedUtc = _parseUtcTimestamp(latestTicket['created_at']);
      if (lastTicketOdo > 0 && (previousOdo <= 0 || ticketCreatedUtc == null || busUpdatedUtc == null || !busUpdatedUtc.isAfter(ticketCreatedUtc))) {
        previousOdo = lastTicketOdo;
      }
    }
    busDict['previous_odometer'] = previousOdo;

    final assignedRoute = await _buildAssignedBusRoutePayload(bus);
    final routeDeactivated = assignedRoute == null && await _isBusRouteDeactivated(bus.id);
    return jsonResponse({
      'bus': busDict,
      'assigned_route': assignedRoute,
      'route_deactivated': routeDeactivated,
    });
  });

  // GET /api/buses/my-route — Driver's assigned bus route with complete ordered stops & arrival times
  router.get('/my-route', (Request request) async {
    final authErr = checkRole(request, ['DRIVER']);
    if (authErr != null) return authErr;
    final driver = getCurrentUser(request)!;

    final row = await DB.queryOne(
      "$_busBaseQuery WHERE b.assigned_driver_id = :did AND b.status = 'ACTIVE'",
      {'did': driver.id},
    );
    if (row == null) {
      return jsonResponse({
        'bus': null,
        'assigned_route': null,
        'route_deactivated': false,
        'message': 'No active bus currently assigned to your profile.',
      });
    }

    final bus = BusModel.fromMap(row);
    final assignedRoute = await _buildAssignedBusRoutePayload(bus);
    final routeDeactivated = assignedRoute == null && await _isBusRouteDeactivated(bus.id);
    return jsonResponse({
      'bus': bus.toDict(),
      'assigned_route': assignedRoute,
      'route_deactivated': routeDeactivated,
      if (routeDeactivated) 'message': 'Assigned bus route is currently deactivated by Administrator.',
    });
  });

  // GET /api/buses/<id>
  router.get('/<id|[0-9]+>', (Request request, String id) async {
    final authErr = checkRole(request, ['ADMIN', 'DRIVER', 'PETROL_BUNK']);
    if (authErr != null) return authErr;

    final row = await DB.queryOne('$_busBaseQuery WHERE b.id = :id', {'id': int.tryParse(id) ?? 0});
    if (row == null) {
      return errorResponse('Bus not found', statusCode: 404);
    }
    return jsonResponse({'bus': BusModel.fromMap(row).toDict()});
  });

  // POST /api/buses
  router.post('/', (Request request) async {
    final authErr = checkRole(request, ['ADMIN']);
    if (authErr != null) return authErr;
    final admin = getCurrentUser(request)!;

    final body = await request.readAsString();
    Map<String, dynamic> data;
    try {
      data = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      return errorResponse('Malformed JSON body.', statusCode: 400);
    }

    final busNumber = data['bus_number']?.toString().trim() ?? '';
    final regNumber = data['registration_number']?.toString().trim().toUpperCase() ?? '';
    final modelName = data['model_name']?.toString().trim() ?? '';
    final tankCapacity = double.tryParse(data['fuel_tank_capacity']?.toString() ?? '150.0') ?? 150.0;
    final fuelType = (data['fuel_type']?.toString() ?? 'DIESEL').trim().toUpperCase();
    final currentOdometer = double.tryParse(data['current_odometer']?.toString() ?? '0.0') ?? 0.0;
    final assignedDriverId = data['assigned_driver_id'] != null ? int.tryParse(data['assigned_driver_id'].toString()) : null;
    final rawRoute = data['bus_route']?.toString().trim();
    final normalizedRoute = BusRouteCatalog.normalizeRoute(rawRoute);

    if (busNumber.isEmpty || regNumber.isEmpty) {
      return errorResponse('bus_number and registration_number are required.');
    }
    if (rawRoute != null && rawRoute.isNotEmpty && normalizedRoute == null) {
      return errorResponse('Invalid bus_route. Must select a valid configured GMIT route.');
    }

    final existingNum = await DB.queryOne('SELECT id FROM buses WHERE bus_number = :bn', {'bn': busNumber});
    if (existingNum != null) {
      return errorResponse('Bus number $busNumber already exists.');
    }

    final existingReg = await DB.queryOne('SELECT id FROM buses WHERE registration_number = :rn', {'rn': regNumber});
    if (existingReg != null) {
      return errorResponse('Registration number $regNumber already exists.');
    }

    final now = IstDateUtils.nowUtc();
    final nowStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

    int? routeId;
    if (normalizedRoute != null) {
      final rr = await DB.queryOne('SELECT id FROM bus_routes WHERE route_name = :rn', {'rn': normalizedRoute});
      if (rr != null) routeId = int.tryParse(rr['id'].toString());
    }

    await DB.execute(
      'INSERT INTO buses (bus_number, registration_number, model_name, fuel_tank_capacity, fuel_type, current_odometer, status, assigned_driver_id, route_id, bus_route, created_at, updated_at) '
      'VALUES (:bn, :rn, :mn, :ftc, :ft, :odo, :st, :did, :rid, :br, :ca, :ua)',
      {
        'bn': busNumber,
        'rn': regNumber,
        'mn': modelName,
        'ftc': tankCapacity,
        'ft': fuelType,
        'odo': currentOdometer,
        'st': (data['status']?.toString().trim().toUpperCase() ?? 'ACTIVE'),
        'did': assignedDriverId,
        'rid': routeId,
        'br': normalizedRoute,
        'ca': nowStr,
        'ua': nowStr,
      },
    );

    final inserted = await DB.queryOne('$_busBaseQuery WHERE b.bus_number = :bn', {'bn': busNumber});
    final busModel = BusModel.fromMap(inserted!);

    await AuthHelpers.logAuditAction(
      userId: admin.id,
      userRole: admin.role,
      action: 'BUS_CREATED',
      entityType: 'BUS',
      entityId: busModel.id,
      moduleName: 'Fleet Management',
      busRoute: busModel.busRoute,
      previousState: null,
      newState: {
        'bus_number': busModel.busNumber,
        'registration_number': busModel.registrationNumber,
        'bus_route': busModel.busRoute,
        'status': busModel.status,
      },
      details: 'Created college bus $busNumber ($regNumber)${busModel.busRoute != null ? ' • Route: ${busModel.busRoute}' : ''}',
    );

    return jsonResponse({
      'message': 'Bus registered successfully.',
      'bus': busModel.toDict(),
    }, statusCode: 201);
  });

  // PUT /api/buses/<id>
  router.put('/<id|[0-9]+>', (Request request, String id) async {
    final authErr = checkRole(request, ['ADMIN']);
    if (authErr != null) return authErr;
    final admin = getCurrentUser(request)!;

    final busId = int.tryParse(id) ?? 0;
    final row = await DB.queryOne('$_busBaseQuery WHERE b.id = :id', {'id': busId});
    if (row == null) {
      return errorResponse('Bus not found', statusCode: 404);
    }
    final oldBus = BusModel.fromMap(row);

    final body = await request.readAsString();
    Map<String, dynamic> data;
    try {
      data = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      return errorResponse('Malformed JSON body.', statusCode: 400);
    }

    final updates = <String, dynamic>{};
    if (data.containsKey('bus_number')) {
      final nextNum = data['bus_number']?.toString().trim() ?? '';
      if (nextNum.isEmpty) return errorResponse('bus_number cannot be empty.');
      final dupNum = await DB.queryOne(
        'SELECT id FROM buses WHERE bus_number = :bn AND id != :id',
        {'bn': nextNum, 'id': busId},
      );
      if (dupNum != null) return errorResponse('Bus number $nextNum already exists.');
      updates['bus_number'] = nextNum;
    }
    if (data.containsKey('registration_number')) {
      final nextReg = data['registration_number']?.toString().trim().toUpperCase() ?? '';
      if (nextReg.isEmpty) return errorResponse('registration_number cannot be empty.');
      final dupReg = await DB.queryOne(
        'SELECT id FROM buses WHERE registration_number = :rn AND id != :id',
        {'rn': nextReg, 'id': busId},
      );
      if (dupReg != null) return errorResponse('Registration number $nextReg already exists.');
      updates['registration_number'] = nextReg;
    }
    if (data.containsKey('model_name')) updates['model_name'] = data['model_name']?.toString().trim();
    if (data.containsKey('fuel_tank_capacity')) updates['fuel_tank_capacity'] = double.tryParse(data['fuel_tank_capacity'].toString());
    if (data.containsKey('fuel_type')) updates['fuel_type'] = data['fuel_type']?.toString().trim().toUpperCase();
    if (data.containsKey('current_odometer')) updates['current_odometer'] = double.tryParse(data['current_odometer'].toString());
    if (data.containsKey('status')) updates['status'] = data['status']?.toString().trim().toUpperCase();
    if (data.containsKey('assigned_driver_id')) {
      final val = data['assigned_driver_id'];
      updates['assigned_driver_id'] = (val != null && val.toString().isNotEmpty) ? int.tryParse(val.toString()) : null;
    }
    if (data.containsKey('bus_route')) {
      final rawRoute = data['bus_route']?.toString().trim();
      final normRoute = BusRouteCatalog.normalizeRoute(rawRoute);
      if (rawRoute != null && rawRoute.isNotEmpty && normRoute == null) {
        return errorResponse('Invalid bus_route. Must select a valid configured GMIT route.');
      }
      updates['bus_route'] = normRoute;
      if (normRoute != null) {
        final rr = await DB.queryOne('SELECT id FROM bus_routes WHERE route_name = :rn', {'rn': normRoute});
        updates['route_id'] = rr != null ? int.tryParse(rr['id'].toString()) : null;
      } else {
        updates['route_id'] = null;
      }
    }

    final now = IstDateUtils.nowUtc();
    final nowStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

    final setSql = StringBuffer();
    final params = <String, dynamic>{'id': busId, 'ua': nowStr};
    updates.forEach((k, v) {
      setSql.write('$k = :$k, ');
      params[k] = v;
    });
    setSql.write('updated_at = :ua');

    await DB.execute('UPDATE buses SET $setSql WHERE id = :id', params);

    final newRouteId = updates.containsKey('route_id')
        ? (updates['route_id'] as int?)
        : oldBus.routeId;
    if (updates.containsKey('route_id') && newRouteId != null && newRouteId != oldBus.routeId) {
      await _syncBusSchedulesToRoute(busId, newRouteId);
    }

    final updatedRow = await DB.queryOne('$_busBaseQuery WHERE b.id = :id', {'id': busId});
    final updatedBus = BusModel.fromMap(updatedRow!);

    final routeChanged = oldBus.busRoute != updatedBus.busRoute;
    await AuthHelpers.logAuditAction(
      userId: admin.id,
      userRole: admin.role,
      action: routeChanged ? 'BUS_ROUTE_CHANGED' : 'BUS_UPDATED',
      entityType: 'BUS',
      entityId: busId,
      moduleName: 'Fleet Management',
      busRoute: updatedBus.busRoute ?? oldBus.busRoute,
      previousState: {
        'bus_number': oldBus.busNumber,
        'bus_route': oldBus.busRoute,
        'assigned_driver_id': oldBus.assignedDriverId,
        'status': oldBus.status,
      },
      newState: {
        'bus_number': updatedBus.busNumber,
        'bus_route': updatedBus.busRoute,
        'assigned_driver_id': updatedBus.assignedDriverId,
        'status': updatedBus.status,
      },
      details: routeChanged
          ? "Updated bus ${updatedBus.busNumber} route from '${oldBus.busRoute ?? 'Unassigned'}' to '${updatedBus.busRoute ?? 'Unassigned'}'"
          : 'Updated details for bus ${updatedBus.busNumber}',
    );

    return jsonResponse({
      'message': 'Bus details updated successfully.',
      'bus': updatedBus.toDict(),
    });
  });

  // DELETE /api/buses/<id>
  router.delete('/<id|[0-9]+>', (Request request, String id) async {
    final authErr = checkRole(request, ['ADMIN']);
    if (authErr != null) return authErr;
    final admin = getCurrentUser(request)!;

    final busId = int.tryParse(id) ?? 0;
    final row = await DB.queryOne('$_busBaseQuery WHERE b.id = :id', {'id': busId});
    if (row == null) {
      return errorResponse('Bus not found', statusCode: 404);
    }
    final oldBus = BusModel.fromMap(row);

    final ticketRef = await DB.queryOne('SELECT COUNT(*) as cnt FROM fuel_tickets WHERE bus_id = :id', {'id': busId});
    final ticketCnt = int.tryParse(ticketRef?['cnt']?.toString() ?? '0') ?? 0;
    final recRef = await DB.queryOne('SELECT COUNT(*) as cnt FROM fuel_records WHERE bus_id = :id', {'id': busId});
    final recCnt = int.tryParse(recRef?['cnt']?.toString() ?? '0') ?? 0;

    if (ticketCnt > 0 || recCnt > 0) {
      return errorResponse(
        'Cannot delete bus ${oldBus.busNumber} because it has existing fuel tickets or records. Set its status to INACTIVE instead.',
        statusCode: 409,
      );
    }

    await DB.execute('DELETE FROM buses WHERE id = :id', {'id': busId});

    await AuthHelpers.logAuditAction(
      userId: admin.id,
      userRole: admin.role,
      action: 'BUS_DELETED',
      entityType: 'BUS',
      entityId: busId,
      moduleName: 'Fleet Management',
      busRoute: oldBus.busRoute,
      previousState: {
        'bus_number': oldBus.busNumber,
        'registration_number': oldBus.registrationNumber,
        'bus_route': oldBus.busRoute,
      },
      newState: null,
      details: 'Deleted college bus ${oldBus.busNumber} (${oldBus.registrationNumber})',
    );

    return jsonResponse({'message': 'Bus ${oldBus.busNumber} deleted successfully.'});
  });

  return router;
}
