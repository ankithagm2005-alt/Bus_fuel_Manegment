import 'dart:convert';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../db.dart';
import '../middleware/auth_middleware.dart';
import '../utils/auth_helpers.dart';
import '../utils/response_utils.dart';

String? _normalizeSqlTime(String? raw, {String? shiftPeriod}) {
  if (raw == null) return null;
  final t = raw.trim();
  if (t.isEmpty) return null;

  final m12 = RegExp(r'^(\d{1,2})[:.](\d{2})\s*(AM|PM)$', caseSensitive: false).firstMatch(t);
  if (m12 != null) {
    var h = int.parse(m12.group(1)!);
    final m = int.parse(m12.group(2)!);
    final mer = m12.group(3)!.toUpperCase();
    if (h < 1 || h > 12 || m < 0 || m > 59) return null;
    if (mer == 'AM') {
      if (h == 12) h = 0;
    } else if (h != 12) {
      h += 12;
    }
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:00';
  }

  final m24 = RegExp(r'^(\d{1,2})[:.](\d{2})(?::(\d{2}))?$').firstMatch(t);
  if (m24 != null) {
    var h = int.parse(m24.group(1)!);
    final m = int.parse(m24.group(2)!);
    final s = m24.group(3) != null ? int.parse(m24.group(3)!) : 0;
    if (h >= 0 && h <= 23 && m >= 0 && m <= 59 && s >= 0 && s <= 59) {
      final sp = (shiftPeriod ?? '').trim().toUpperCase();
      if (sp == 'EVENING' && h >= 1 && h <= 11) {
        h += 12;
      }
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
  }
  return null;
}

Router scheduleRoutes() {
  final router = Router();

  // GET /api/schedules — Admin overview of all routes (with stops), active buses, and configured schedules
  router.get('/', (Request request) async {
    final authErr = checkRole(request, ['ADMIN']);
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
        'route_id': rid,
        'stop_order': int.parse(s['stop_order'].toString()),
        'stop_name': s['stop_name']?.toString() ?? '',
        'default_time_24h': s['default_time_24h']?.toString(),
        'default_time_formatted': s['default_time_formatted']?.toString(),
      });
    }

    final routes = routeRows.map((r) {
      final rid = int.parse(r['id'].toString());
      return {
        'id': rid,
        'route_name': r['route_name']?.toString() ?? '',
        'direction': r['direction']?.toString() ?? 'GMIT Campus Route',
        'stops': stopsByRoute[rid] ?? <Map<String, dynamic>>[],
      };
    }).toList();

    final busRows = await DB.queryRows(
      'SELECT id, bus_number, registration_number, model_name, status, bus_route '
      'FROM buses ORDER BY bus_number ASC',
    );
    final buses = busRows.map((b) {
      return {
        'id': int.parse(b['id'].toString()),
        'bus_number': b['bus_number']?.toString() ?? '',
        'registration_number': b['registration_number']?.toString() ?? '',
        'model_name': b['model_name']?.toString() ?? '',
        'status': b['status']?.toString() ?? 'ACTIVE',
        'bus_route': b['bus_route']?.toString(),
      };
    }).toList();

    final schedRows = await DB.queryRows('''
      SELECT bs.id, bs.bus_id, bs.route_id, bs.shift_period, bs.shift_number, bs.is_active,
             b.bus_number, b.registration_number, br.route_name
      FROM bus_schedules bs
      INNER JOIN buses b ON bs.bus_id = b.id
      INNER JOIN bus_routes br ON bs.route_id = br.id
      ORDER BY bs.shift_period ASC, bs.shift_number ASC, b.bus_number ASC
    ''');

    final stRows = await DB.queryRows('''
      SELECT st.schedule_id, st.route_stop_id, rs.stop_order, rs.stop_name,
             TIME_FORMAT(st.arrival_time, '%H:%i') AS arrival_time_24h,
             TIME_FORMAT(st.arrival_time, '%h:%i %p') AS arrival_time_formatted
      FROM bus_schedule_stop_times st
      INNER JOIN route_stops rs ON st.route_stop_id = rs.id
      ORDER BY st.schedule_id ASC, rs.stop_order ASC
    ''');

    final stBySched = <int, List<Map<String, dynamic>>>{};
    for (final st in stRows) {
      final sid = int.parse(st['schedule_id'].toString());
      stBySched.putIfAbsent(sid, () => []).add({
        'route_stop_id': int.parse(st['route_stop_id'].toString()),
        'stop_order': int.parse(st['stop_order'].toString()),
        'stop_name': st['stop_name']?.toString() ?? '',
        'arrival_time_24h': st['arrival_time_24h']?.toString() ?? '',
        'arrival_time_formatted': st['arrival_time_formatted']?.toString() ?? '',
      });
    }

    final schedules = schedRows.map((sc) {
      final sid = int.parse(sc['id'].toString());
      final period = sc['shift_period']?.toString() ?? 'MORNING';
      final snum = int.tryParse(sc['shift_number']?.toString() ?? '1') ?? 1;
      final times = stBySched[sid] ?? <Map<String, dynamic>>[];
      return {
        'id': sid,
        'bus_id': int.parse(sc['bus_id'].toString()),
        'bus_number': sc['bus_number']?.toString() ?? '',
        'registration_number': sc['registration_number']?.toString() ?? '',
        'route_id': int.parse(sc['route_id'].toString()),
        'route_name': sc['route_name']?.toString() ?? '',
        'shift_period': period,
        'shift_number': snum,
        'shift_label': '${period == 'MORNING' ? 'Morning' : 'Evening'} • Shift $snum',
        'is_active': sc['is_active'] == 1 ||
            sc['is_active'] == true ||
            sc['is_active']?.toString() == '1' ||
            sc['is_active']?.toString().toLowerCase() == 'true',
        'stop_times': times,
      };
    }).toList();

    return jsonResponse({
      'routes': routes,
      'buses': buses,
      'schedules': schedules,
    });
  });

  // POST /api/schedules — Admin creates a bus shift schedule with exact stop-wise times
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

    final busId = int.tryParse(data['bus_id']?.toString() ?? '');
    final routeId = int.tryParse(data['route_id']?.toString() ?? '');
    final shiftPeriod = (data['shift_period']?.toString() ?? '').trim().toUpperCase();
    final shiftNumber = int.tryParse(data['shift_number']?.toString() ?? '');
    final isActive = data.containsKey('is_active')
        ? ((data['is_active'] == true || data['is_active'] == 1) ? 1 : 0)
        : 1;
    final rawStopTimes = (data['stop_times'] as List?) ?? [];

    if (busId == null || routeId == null || shiftNumber == null) {
      return errorResponse('bus_id, route_id, shift_period, and shift_number are required.');
    }
    if (shiftPeriod != 'MORNING' && shiftPeriod != 'EVENING') {
      return errorResponse('shift_period must be MORNING or EVENING.');
    }
    final maxShift = shiftPeriod == 'MORNING' ? 3 : 2;
    if (shiftNumber < 1 || shiftNumber > maxShift) {
      return errorResponse('shift_number for $shiftPeriod must be between 1 and $maxShift.');
    }

    final busRow = await DB.queryOne('SELECT id, bus_number, bus_route FROM buses WHERE id = :id', {'id': busId});
    if (busRow == null) return errorResponse('Bus not found.', statusCode: 404);

    final routeRow = await DB.queryOne('SELECT id, route_name FROM bus_routes WHERE id = :id', {'id': routeId});
    if (routeRow == null) return errorResponse('Route not found.', statusCode: 404);

    final dupRow = await DB.queryOne(
      'SELECT id FROM bus_schedules WHERE bus_id = :bid AND shift_period = :sp AND shift_number = :sn',
      {'bid': busId, 'sp': shiftPeriod, 'sn': shiftNumber},
    );
    if (dupRow != null) {
      return errorResponse(
        '${busRow['bus_number']} already has a configured schedule for $shiftPeriod Shift $shiftNumber. Edit or delete it instead.',
        statusCode: 409,
      );
    }

    final expectedStops = await DB.queryRows(
      'SELECT id, stop_name FROM route_stops WHERE route_id = :rid ORDER BY stop_order ASC',
      {'rid': routeId},
    );
    if (expectedStops.isEmpty) {
      return errorResponse('Selected route has no stops configured.');
    }

    final stopTimeMap = <int, String>{};
    for (final item in rawStopTimes) {
      if (item is! Map) continue;
      final sid = int.tryParse(item['route_stop_id']?.toString() ?? '');
      final normTime = _normalizeSqlTime(item['arrival_time']?.toString(), shiftPeriod: shiftPeriod);
      if (sid != null && normTime != null) {
        stopTimeMap[sid] = normTime;
      }
    }

    final timeExample = shiftPeriod == 'EVENING' ? '04:15' : '07:15';
    for (final stop in expectedStops) {
      final sid = int.parse(stop['id'].toString());
      if (!stopTimeMap.containsKey(sid)) {
        return errorResponse(
          'Please enter a valid arrival time (e.g. $timeExample) for stop "${stop['stop_name']}".',
        );
      }
    }

    await DB.execute(
      'INSERT INTO bus_schedules (bus_id, route_id, shift_period, shift_number, is_active, created_by) '
      'VALUES (:bid, :rid, :sp, :sn, :act, :cb)',
      {
        'bid': busId,
        'rid': routeId,
        'sp': shiftPeriod,
        'sn': shiftNumber,
        'act': isActive,
        'cb': admin.id,
      },
    );

    final inserted = await DB.queryOne(
      'SELECT id FROM bus_schedules WHERE bus_id = :bid AND shift_period = :sp AND shift_number = :sn',
      {'bid': busId, 'sp': shiftPeriod, 'sn': shiftNumber},
    );
    final scheduleId = int.parse(inserted!['id'].toString());

    for (final stop in expectedStops) {
      final sid = int.parse(stop['id'].toString());
      await DB.execute(
        'INSERT INTO bus_schedule_stop_times (schedule_id, route_stop_id, arrival_time) '
        'VALUES (:scid, :rsid, :at)',
        {'scid': scheduleId, 'rsid': sid, 'at': stopTimeMap[sid]},
      );
    }

    if ((busRow['bus_route']?.toString().trim() ?? '').isEmpty) {
      await DB.execute(
        'UPDATE buses SET bus_route = :br, route_id = :rid WHERE id = :bid',
        {'br': routeRow['route_name'], 'rid': routeId, 'bid': busId},
      );
    }

    await AuthHelpers.logAuditAction(
      userId: admin.id,
      userRole: admin.role,
      action: 'BUS_SCHEDULE_CREATED',
      entityType: 'BUS',
      entityId: busId,
      moduleName: 'Bus Schedules',
      busRoute: routeRow['route_name']?.toString(),
      newState: {
        'schedule_id': scheduleId,
        'bus_number': busRow['bus_number'],
        'shift': '$shiftPeriod Shift $shiftNumber',
      },
      details: 'Created $shiftPeriod Shift $shiftNumber schedule for ${busRow['bus_number']} on ${routeRow['route_name']}.',
    );

    return jsonResponse({'message': 'Bus schedule saved successfully.', 'schedule_id': scheduleId}, statusCode: 201);
  });

  // PUT /api/schedules/<id> — Admin updates an existing schedule & its stop times
  router.put('/<id|[0-9]+>', (Request request, String id) async {
    final authErr = checkRole(request, ['ADMIN']);
    if (authErr != null) return authErr;
    final admin = getCurrentUser(request)!;

    final scheduleId = int.tryParse(id) ?? 0;
    final existing = await DB.queryOne('SELECT * FROM bus_schedules WHERE id = :id', {'id': scheduleId});
    if (existing == null) return errorResponse('Schedule not found.', statusCode: 404);

    final body = await request.readAsString();
    Map<String, dynamic> data;
    try {
      data = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      return errorResponse('Malformed JSON body.', statusCode: 400);
    }

    final busId = int.tryParse(data['bus_id']?.toString() ?? '') ?? int.parse(existing['bus_id'].toString());
    final routeId = int.tryParse(data['route_id']?.toString() ?? '') ?? int.parse(existing['route_id'].toString());
    final shiftPeriod = (data['shift_period']?.toString() ?? existing['shift_period'].toString()).trim().toUpperCase();
    final shiftNumber = int.tryParse(data['shift_number']?.toString() ?? '') ?? int.parse(existing['shift_number'].toString());
    final isActive = data.containsKey('is_active')
        ? ((data['is_active'] == true || data['is_active'] == 1) ? 1 : 0)
        : int.parse(existing['is_active'].toString());

    if (shiftPeriod != 'MORNING' && shiftPeriod != 'EVENING') {
      return errorResponse('shift_period must be MORNING or EVENING.');
    }
    final maxShift = shiftPeriod == 'MORNING' ? 3 : 2;
    if (shiftNumber < 1 || shiftNumber > maxShift) {
      return errorResponse('shift_number for $shiftPeriod must be between 1 and $maxShift.');
    }

    final conflict = await DB.queryOne(
      'SELECT id FROM bus_schedules WHERE bus_id = :bid AND shift_period = :sp AND shift_number = :sn AND id != :id',
      {'bid': busId, 'sp': shiftPeriod, 'sn': shiftNumber, 'id': scheduleId},
    );
    if (conflict != null) {
      return errorResponse('Another schedule already exists for this bus and shift.', statusCode: 409);
    }

    final routeRow = await DB.queryOne('SELECT route_name FROM bus_routes WHERE id = :id', {'id': routeId});
    if (routeRow == null) return errorResponse('Route not found.', statusCode: 404);

    if (data.containsKey('stop_times')) {
      final rawStopTimes = (data['stop_times'] as List?) ?? [];
      final expectedStops = await DB.queryRows(
        'SELECT id, stop_name FROM route_stops WHERE route_id = :rid ORDER BY stop_order ASC',
        {'rid': routeId},
      );
      final stopTimeMap = <int, String>{};
      for (final item in rawStopTimes) {
        if (item is! Map) continue;
        final sid = int.tryParse(item['route_stop_id']?.toString() ?? '');
        final normTime = _normalizeSqlTime(item['arrival_time']?.toString(), shiftPeriod: shiftPeriod);
        if (sid != null && normTime != null) {
          stopTimeMap[sid] = normTime;
        }
      }
      final timeExample = shiftPeriod == 'EVENING' ? '04:15' : '07:15';
      for (final stop in expectedStops) {
        final sid = int.parse(stop['id'].toString());
        if (!stopTimeMap.containsKey(sid)) {
          return errorResponse('Please enter a valid arrival time (e.g. $timeExample) for stop "${stop['stop_name']}".');
        }
      }

      await DB.execute('DELETE FROM bus_schedule_stop_times WHERE schedule_id = :id', {'id': scheduleId});
      for (final stop in expectedStops) {
        final sid = int.parse(stop['id'].toString());
        await DB.execute(
          'INSERT INTO bus_schedule_stop_times (schedule_id, route_stop_id, arrival_time) VALUES (:scid, :rsid, :at)',
          {'scid': scheduleId, 'rsid': sid, 'at': stopTimeMap[sid]},
        );
      }
    }

    final prevActive = int.tryParse(existing['is_active'].toString()) ?? 1;
    await DB.execute(
      'UPDATE bus_schedules SET bus_id = :bid, route_id = :rid, shift_period = :sp, shift_number = :sn, is_active = :act WHERE id = :id',
      {
        'bid': busId,
        'rid': routeId,
        'sp': shiftPeriod,
        'sn': shiftNumber,
        'act': isActive,
        'id': scheduleId,
      },
    );

    final statusOnlyToggle = !data.containsKey('stop_times') && isActive != prevActive;
    final actionName = statusOnlyToggle
        ? (isActive == 1 ? 'BUS_SCHEDULE_ACTIVATED' : 'BUS_SCHEDULE_DEACTIVATED')
        : 'BUS_SCHEDULE_UPDATED';
    await AuthHelpers.logAuditAction(
      userId: admin.id,
      userRole: admin.role,
      action: actionName,
      entityType: 'BUS',
      entityId: busId,
      moduleName: 'Bus Schedules',
      busRoute: routeRow['route_name']?.toString(),
      details: statusOnlyToggle
          ? '${isActive == 1 ? 'Activated' : 'Deactivated'} schedule #$scheduleId ($shiftPeriod Shift $shiftNumber on ${routeRow['route_name']}).'
          : 'Updated schedule #$scheduleId ($shiftPeriod Shift $shiftNumber on ${routeRow['route_name']}).',
    );

    return jsonResponse({
      'message': statusOnlyToggle
          ? (isActive == 1 ? 'Route schedule activated.' : 'Route schedule deactivated.')
          : 'Schedule updated successfully.',
    });
  });

  // DELETE /api/schedules/<id>
  router.delete('/<id|[0-9]+>', (Request request, String id) async {
    final authErr = checkRole(request, ['ADMIN']);
    if (authErr != null) return authErr;
    final admin = getCurrentUser(request)!;

    final scheduleId = int.tryParse(id) ?? 0;
    final existing = await DB.queryOne(
      'SELECT bs.*, br.route_name, b.bus_number FROM bus_schedules bs '
      'LEFT JOIN bus_routes br ON bs.route_id = br.id '
      'LEFT JOIN buses b ON bs.bus_id = b.id '
      'WHERE bs.id = :id',
      {'id': scheduleId},
    );
    if (existing == null) return errorResponse('Schedule not found.', statusCode: 404);

    await DB.execute('DELETE FROM bus_schedules WHERE id = :id', {'id': scheduleId});

    await AuthHelpers.logAuditAction(
      userId: admin.id,
      userRole: admin.role,
      action: 'BUS_SCHEDULE_DELETED',
      entityType: 'BUS',
      entityId: int.tryParse(existing['bus_id'].toString()) ?? 0,
      moduleName: 'Bus Schedules',
      busRoute: existing['route_name']?.toString(),
      details: 'Deleted ${existing['shift_period']} Shift ${existing['shift_number']} schedule for ${existing['bus_number']}.',
    );

    return jsonResponse({'message': 'Schedule deleted successfully.'});
  });

  return router;
}
