import 'dart:convert';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../db.dart';
import '../middleware/auth_middleware.dart';
import '../models/user_model.dart';
import '../utils/auth_helpers.dart';
import '../utils/date_utils.dart';
import '../utils/response_utils.dart';

const _dayNames = [
  '',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const _monthAbbr = [
  '',
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

Map<String, dynamic> _istTodayInfo() {
  final nowIst = IstDateUtils.nowIst();
  final dateLabel = '${nowIst.day.toString().padLeft(2, '0')} ${_monthAbbr[nowIst.month]} ${nowIst.year}';
  final dayName = _dayNames[nowIst.weekday];
  final time24 = '${nowIst.hour.toString().padLeft(2, '0')}:'
      '${nowIst.minute.toString().padLeft(2, '0')}:'
      '${nowIst.second.toString().padLeft(2, '0')}';
  final h12 = nowIst.hour == 0 ? 12 : (nowIst.hour > 12 ? nowIst.hour - 12 : nowIst.hour);
  final mer = nowIst.hour >= 12 ? 'PM' : 'AM';
  final time12 = '${h12.toString().padLeft(2, '0')}:${nowIst.minute.toString().padLeft(2, '0')} $mer';

  return {
    'date_label': dateLabel,
    'day_name': dayName,
    'full_date_label': '$dayName, $dateLabel',
    'current_time_24h': time24,
    'current_time_ist': time12,
  };
}

Router studentRoutes() {
  final router = Router();

  // POST /api/student/login — Dedicated Student Authentication (separated from Admin/Driver/Bunk)
  router.post('/login', (Request request) async {
    final body = await request.readAsString();
    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      return errorResponse('Malformed JSON body.', statusCode: 400);
    }

    final identifier = data['identifier']?.toString().trim() ?? '';
    final password = data['password']?.toString() ?? '';

    if (identifier.isEmpty || password.isEmpty) {
      return errorResponse('Student username/email and password are required.', statusCode: 400);
    }

    final userRow = await DB.queryOne(
      'SELECT * FROM users WHERE username = :id OR email = :id_lower',
      {'id': identifier, 'id_lower': identifier.toLowerCase()},
    );
    if (userRow == null) {
      return errorResponse('Invalid student credentials.', statusCode: 401);
    }

    final userModel = UserModel.fromMap(userRow);
    if (userModel.role != 'STUDENT') {
      return errorResponse(
        'Access denied. Non-student accounts (${userModel.role}) must sign in using the main Admin / Driver / Bunk login tabs.',
        statusCode: 403,
      );
    }

    final passwordHash = userRow['password_hash']?.toString();
    final isValid = AuthHelpers.checkPassword(
      password: password,
      passwordHash: passwordHash,
      username: userModel.username,
      role: userModel.role,
    );
    if (!isValid) {
      return errorResponse('Invalid student credentials.', statusCode: 401);
    }

    if (!userModel.isActive) {
      return errorResponse('Student account has been deactivated. Please contact Administrator.', statusCode: 403);
    }

    await DB.execute(
      'INSERT IGNORE INTO student_profiles (user_id, selected_stop_name) VALUES (:uid, NULL)',
      {'uid': userModel.id},
    );
    final profileRow = await DB.queryOne(
      'SELECT selected_stop_name FROM student_profiles WHERE user_id = :uid',
      {'uid': userModel.id},
    );

    final token = AuthHelpers.generateAccessToken(
      userId: userModel.id,
      username: userModel.username,
      role: userModel.role,
    );

    await AuthHelpers.logAuditAction(
      userId: userModel.id,
      userRole: userModel.role,
      action: 'STUDENT_LOGIN',
      entityType: 'USER',
      entityId: userModel.id,
      moduleName: 'Student Portal',
      details: 'Student ${userModel.username} (${userModel.fullName}) signed into Student Portal.',
    );

    return jsonResponse({
      'message': 'Student authentication successful.',
      'access_token': token,
      'user': userModel.toDict(),
      'selected_stop_name': profileRow?['selected_stop_name']?.toString(),
      'today': _istTodayInfo(),
      'policies': {'role': userModel.role},
    });
  });

  // GET /api/student/me
  router.get('/me', (Request request) async {
    final authErr = checkRole(request, ['STUDENT']);
    if (authErr != null) return authErr;
    final student = getCurrentUser(request)!;

    await DB.execute(
      'INSERT IGNORE INTO student_profiles (user_id, selected_stop_name) VALUES (:uid, NULL)',
      {'uid': student.id},
    );
    final profileRow = await DB.queryOne(
      'SELECT selected_stop_name FROM student_profiles WHERE user_id = :uid',
      {'uid': student.id},
    );

    final userRow = await DB.queryOne('SELECT * FROM users WHERE id = :id AND is_active = 1', {'id': student.id});
    if (userRow == null) {
      return errorResponse('Student account not found or inactive.', statusCode: 404);
    }

    return jsonResponse({
      'user': UserModel.fromMap(userRow).toDict(),
      'selected_stop_name': profileRow?['selected_stop_name']?.toString(),
      'today': _istTodayInfo(),
    });
  });

  // GET /api/student/stops — Lists all distinct pickup stops from MySQL route_stops
  router.get('/stops', (Request request) async {
    final authErr = checkRole(request, ['STUDENT']);
    if (authErr != null) return authErr;
    final student = getCurrentUser(request)!;

    final profileRow = await DB.queryOne(
      'SELECT selected_stop_name FROM student_profiles WHERE user_id = :uid',
      {'uid': student.id},
    );

    final rows = await DB.queryRows('''
      SELECT rs.stop_name,
             GROUP_CONCAT(DISTINCT br.route_name ORDER BY br.id SEPARATOR ' | ') AS routes_list,
             COUNT(DISTINCT br.id) AS route_count
      FROM route_stops rs
      INNER JOIN bus_routes br ON rs.route_id = br.id AND br.is_active = 1
      GROUP BY rs.stop_name
      ORDER BY rs.stop_name ASC
    ''');

    final stops = rows.map((r) {
      return {
        'stop_name': r['stop_name']?.toString() ?? '',
        'routes_summary': r['routes_list']?.toString() ?? '',
        'route_count': int.tryParse(r['route_count']?.toString() ?? '0') ?? 0,
      };
    }).toList();

    return jsonResponse({
      'selected_stop_name': profileRow?['selected_stop_name']?.toString(),
      'stops': stops,
    });
  });

  // PUT /api/student/pickup-stop — Persists student's selected pickup stop in MySQL
  router.put('/pickup-stop', (Request request) async {
    final authErr = checkRole(request, ['STUDENT']);
    if (authErr != null) return authErr;
    final student = getCurrentUser(request)!;

    final body = await request.readAsString();
    Map<String, dynamic> data;
    try {
      data = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      return errorResponse('Malformed JSON body.', statusCode: 400);
    }

    final rawStop = data['stop_name']?.toString().trim() ?? '';
    if (rawStop.isEmpty) {
      return errorResponse('stop_name is required.', statusCode: 400);
    }

    final validStop = await DB.queryOne(
      'SELECT rs.stop_name FROM route_stops rs '
      'INNER JOIN bus_routes br ON rs.route_id = br.id AND br.is_active = 1 '
      'WHERE LOWER(TRIM(rs.stop_name)) = LOWER(:sn) LIMIT 1',
      {'sn': rawStop},
    );
    if (validStop == null) {
      return errorResponse('Selected pickup stop does not exist in configured routes.', statusCode: 400);
    }
    final canonicalStopName = validStop['stop_name'].toString();

    final prevRow = await DB.queryOne(
      'SELECT selected_stop_name FROM student_profiles WHERE user_id = :uid',
      {'uid': student.id},
    );
    final prevStop = prevRow?['selected_stop_name']?.toString();

    await DB.execute('''
      INSERT INTO student_profiles (user_id, selected_stop_name)
      VALUES (:uid, :sn)
      ON DUPLICATE KEY UPDATE selected_stop_name = VALUES(selected_stop_name)
    ''', {'uid': student.id, 'sn': canonicalStopName});

    await AuthHelpers.logAuditAction(
      userId: student.id,
      userRole: student.role,
      action: 'STUDENT_PICKUP_STOP_UPDATED',
      entityType: 'USER',
      entityId: student.id,
      moduleName: 'Student Portal',
      previousState: {'selected_stop_name': prevStop},
      newState: {'selected_stop_name': canonicalStopName},
      details: "Student ${student.username} updated pickup stop to '$canonicalStopName'.",
    );

    return jsonResponse({
      'message': 'Pickup stop updated to $canonicalStopName.',
      'selected_stop_name': canonicalStopName,
    });
  });

  // GET /api/student/schedules?shift_period=MORNING|EVENING&shift_number=1..3
  router.get('/schedules', (Request request) async {
    final authErr = checkRole(request, ['STUDENT']);
    if (authErr != null) return authErr;
    final student = getCurrentUser(request)!;

    final shiftPeriod = (request.url.queryParameters['shift_period'] ?? 'MORNING').trim().toUpperCase();
    if (shiftPeriod != 'MORNING' && shiftPeriod != 'EVENING') {
      return errorResponse('shift_period must be MORNING or EVENING.', statusCode: 400);
    }
    final maxShift = shiftPeriod == 'MORNING' ? 3 : 2;
    final rawShiftParam = request.url.queryParameters['shift_number']?.trim().toLowerCase();
    int? shiftNumber;
    if (rawShiftParam != null && rawShiftParam.isNotEmpty && rawShiftParam != 'all' && rawShiftParam != '0') {
      shiftNumber = int.tryParse(rawShiftParam);
      if (shiftNumber == null || shiftNumber < 1 || shiftNumber > maxShift) {
        return errorResponse('shift_number for $shiftPeriod must be between 1 and $maxShift.', statusCode: 400);
      }
    }

    final profileRow = await DB.queryOne(
      'SELECT selected_stop_name FROM student_profiles WHERE user_id = :uid',
      {'uid': student.id},
    );
    final queryStop = request.url.queryParameters['stop_name']?.trim();
    final selectedStop = (queryStop != null && queryStop.isNotEmpty)
        ? queryStop
        : profileRow?['selected_stop_name']?.toString();

    final today = _istTodayInfo();
    final current24h = today['current_time_24h'].toString();

    if (selectedStop == null || selectedStop.trim().isEmpty) {
      return jsonResponse({
        'selected_stop_name': null,
        'shift_period': shiftPeriod,
        'shift_number': shiftNumber,
        'today': today,
        'buses': <Map<String, dynamic>>[],
      });
    }

    final shiftClause = shiftNumber != null ? 'AND bs.shift_number = :snum' : '';
    final params = <String, dynamic>{
      'sn': selectedStop,
      'sp': shiftPeriod,
      if (shiftNumber != null) 'snum': shiftNumber,
    };

    final rows = await DB.queryRows('''
      SELECT bs.id AS schedule_id,
             bs.shift_period,
             bs.shift_number,
             b.id AS bus_id,
             b.bus_number,
             b.registration_number,
             b.model_name,
             drv.full_name AS driver_name,
             br.id AS route_id,
             br.route_name,
             br.direction,
             rs.id AS route_stop_id,
             rs.stop_order,
             rs.stop_name,
             TIME_FORMAT(st.arrival_time, '%H:%i:%s') AS arrival_time_24h,
             TIME_FORMAT(st.arrival_time, '%h:%i %p') AS arrival_time_formatted,
             (SELECT COUNT(*) FROM route_stops rs_all WHERE rs_all.route_id = br.id) AS total_stops,
             (SELECT rs_first.stop_name FROM route_stops rs_first WHERE rs_first.route_id = br.id ORDER BY rs_first.stop_order ASC LIMIT 1) AS start_stop,
             (SELECT rs_last.stop_name FROM route_stops rs_last WHERE rs_last.route_id = br.id ORDER BY rs_last.stop_order DESC LIMIT 1) AS end_stop
      FROM bus_schedules bs
      INNER JOIN buses b ON bs.bus_id = b.id AND b.status = 'ACTIVE'
      LEFT JOIN users drv ON b.assigned_driver_id = drv.id
      INNER JOIN bus_routes br ON bs.route_id = br.id AND br.is_active = 1
      INNER JOIN route_stops rs ON rs.route_id = br.id AND LOWER(TRIM(rs.stop_name)) = LOWER(TRIM(:sn))
      INNER JOIN bus_schedule_stop_times st ON st.schedule_id = bs.id AND st.route_stop_id = rs.id
      WHERE bs.is_active = 1
        AND bs.shift_period = :sp
        $shiftClause
      ORDER BY st.arrival_time ASC, bs.shift_number ASC, rs.stop_order ASC, bs.id ASC
    ''', params);

    // Deduplicate by schedule_id if a loop route visits a stop twice (keeps earliest arrival)
    final seenScheduleIds = <int>{};
    final seenBusIds = <int>{};
    final buses = <Map<String, dynamic>>[];
    bool assignedNextBus = false;

    for (final r in rows) {
      final schedId = int.parse(r['schedule_id'].toString());
      if (!seenScheduleIds.add(schedId)) continue;
      final busId = int.parse(r['bus_id'].toString());
      seenBusIds.add(busId);

      final snum = int.tryParse(r['shift_number']?.toString() ?? '1') ?? 1;
      final arr24 = r['arrival_time_24h']?.toString() ?? '00:00:00';
      final isUpcoming = arr24.compareTo(current24h) >= 0;
      bool isNextBus = false;
      if (isUpcoming && !assignedNextBus) {
        isNextBus = true;
        assignedNextBus = true;
      }

      buses.add({
        'schedule_id': schedId,
        'bus_id': busId,
        'bus_number': r['bus_number']?.toString() ?? '',
        'registration_number': r['registration_number']?.toString() ?? '',
        'model_name': r['model_name']?.toString() ?? '',
        'driver_name': r['driver_name']?.toString(),
        'route_id': int.parse(r['route_id'].toString()),
        'route_name': r['route_name']?.toString() ?? '',
        'direction': r['direction']?.toString() ?? 'GMIT Campus Route',
        'start_stop': r['start_stop']?.toString() ?? '',
        'end_stop': r['end_stop']?.toString() ?? '',
        'total_stops': int.tryParse(r['total_stops']?.toString() ?? '0') ?? 0,
        'shift_period': shiftPeriod,
        'shift_number': snum,
        'shift_label': '${shiftPeriod == 'MORNING' ? 'Morning' : 'Evening'} • Shift $snum',
        'pickup_stop_name': r['stop_name']?.toString() ?? selectedStop,
        'pickup_stop_order': int.tryParse(r['stop_order']?.toString() ?? '0') ?? 0,
        'scheduled_arrival': r['arrival_time_formatted']?.toString() ?? '',
        'scheduled_arrival_24h': arr24,
        'schedule_type': 'FIXED TIMETABLE',
        'is_upcoming': isUpcoming,
        'is_next_bus': isNextBus,
      });
    }

    // Also surface ACTIVE Fleet-assigned buses whose assigned route serves this stop
    // when they don't already have a scheduled entry for Morning Shift 1.
    if (shiftPeriod == 'MORNING' && (shiftNumber == null || shiftNumber == 1)) {
      final fleetRows = await DB.queryRows('''
        SELECT b.id AS bus_id,
               b.bus_number,
               b.registration_number,
               b.model_name,
               drv.full_name AS driver_name,
               br.id AS route_id,
               br.route_name,
               br.direction,
               rs.stop_order,
               rs.stop_name,
               TIME_FORMAT(rs.default_arrival_time, '%H:%i:%s') AS default_time_24h,
               TIME_FORMAT(rs.default_arrival_time, '%h:%i %p') AS default_time_formatted,
               (SELECT COUNT(*) FROM route_stops rs_all WHERE rs_all.route_id = br.id) AS total_stops,
               (SELECT rs_first.stop_name FROM route_stops rs_first WHERE rs_first.route_id = br.id ORDER BY rs_first.stop_order ASC LIMIT 1) AS start_stop,
               (SELECT rs_last.stop_name FROM route_stops rs_last WHERE rs_last.route_id = br.id ORDER BY rs_last.stop_order DESC LIMIT 1) AS end_stop
        FROM buses b
        LEFT JOIN users drv ON b.assigned_driver_id = drv.id
        INNER JOIN bus_routes br ON br.is_active = 1
          AND (b.route_id = br.id OR (b.route_id IS NULL AND LOWER(TRIM(b.bus_route)) = LOWER(TRIM(br.route_name))))
        INNER JOIN route_stops rs ON rs.route_id = br.id AND LOWER(TRIM(rs.stop_name)) = LOWER(TRIM(:sn))
        WHERE b.status = 'ACTIVE'
          AND NOT EXISTS (
            SELECT 1 FROM bus_schedules bs_any
            WHERE bs_any.bus_id = b.id AND bs_any.shift_period = 'MORNING' AND bs_any.shift_number = 1
          )
        ORDER BY b.bus_number ASC, rs.stop_order ASC
      ''', {'sn': selectedStop});

      for (final r in fleetRows) {
        final busId = int.parse(r['bus_id'].toString());
        if (!seenBusIds.add(busId)) continue;

        final def24 = r['default_time_24h']?.toString() ?? '';
        final defFormatted = r['default_time_formatted']?.toString() ?? '';
        final hasDef = def24.isNotEmpty;
        final isUpcoming = hasDef && def24.compareTo(current24h) >= 0;
        bool isNextBus = false;
        if (isUpcoming && !assignedNextBus) {
          isNextBus = true;
          assignedNextBus = true;
        }

        buses.add({
          'schedule_id': 0,
          'bus_id': busId,
          'bus_number': r['bus_number']?.toString() ?? '',
          'registration_number': r['registration_number']?.toString() ?? '',
          'model_name': r['model_name']?.toString() ?? '',
          'driver_name': r['driver_name']?.toString(),
          'route_id': int.parse(r['route_id'].toString()),
          'route_name': r['route_name']?.toString() ?? '',
          'direction': r['direction']?.toString() ?? 'GMIT Campus Route',
          'start_stop': r['start_stop']?.toString() ?? '',
          'end_stop': r['end_stop']?.toString() ?? '',
          'total_stops': int.tryParse(r['total_stops']?.toString() ?? '0') ?? 0,
          'shift_period': 'MORNING',
          'shift_number': 1,
          'shift_label': 'Assigned Route',
          'pickup_stop_name': r['stop_name']?.toString() ?? selectedStop,
          'pickup_stop_order': int.tryParse(r['stop_order']?.toString() ?? '0') ?? 0,
          'scheduled_arrival': hasDef ? defFormatted : 'Assigned Route',
          'scheduled_arrival_24h': hasDef ? def24 : '99:99:99',
          'schedule_type': 'ASSIGNED ROUTE',
          'is_upcoming': isUpcoming,
          'is_next_bus': isNextBus,
        });
      }
    }

    return jsonResponse({
      'selected_stop_name': selectedStop,
      'shift_period': shiftPeriod,
      'shift_number': shiftNumber,
      'today': today,
      'buses': buses,
    });
  });

  // GET /api/student/schedules/bus/<busId> — Complete ordered stop-wise route for a fleet-assigned bus without custom schedule
  router.get('/schedules/bus/<busId|[0-9]+>', (Request request, String busId) async {
    final authErr = checkRole(request, ['STUDENT']);
    if (authErr != null) return authErr;
    final student = getCurrentUser(request)!;

    final bid = int.tryParse(busId) ?? 0;
    final busRow = await DB.queryOne('''
      SELECT b.id AS bus_id,
             b.bus_number,
             b.registration_number,
             b.model_name,
             drv.full_name AS driver_name,
             br.id AS route_id,
             br.route_name,
             br.direction
      FROM buses b
      LEFT JOIN users drv ON b.assigned_driver_id = drv.id
      INNER JOIN bus_routes br ON br.is_active = 1
        AND (b.route_id = br.id OR (b.route_id IS NULL AND LOWER(TRIM(b.bus_route)) = LOWER(TRIM(br.route_name))))
      WHERE b.id = :bid AND b.status = 'ACTIVE'
    ''', {'bid': bid});

    if (busRow == null) {
      return errorResponse('Assigned bus route not found.', statusCode: 404);
    }

    final profileRow = await DB.queryOne(
      'SELECT selected_stop_name FROM student_profiles WHERE user_id = :uid',
      {'uid': student.id},
    );
    final selectedStop = (profileRow?['selected_stop_name']?.toString() ?? '').trim().toLowerCase();

    final stopRows = await DB.queryRows('''
      SELECT rs.id AS route_stop_id,
             rs.stop_order,
             rs.stop_name,
             TIME_FORMAT(rs.default_arrival_time, '%H:%i:%s') AS arrival_time_24h,
             TIME_FORMAT(rs.default_arrival_time, '%h:%i %p') AS arrival_time_formatted
      FROM route_stops rs
      WHERE rs.route_id = :rid
      ORDER BY rs.stop_order ASC
    ''', {'rid': int.parse(busRow['route_id'].toString())});

    final stops = <Map<String, dynamic>>[];
    for (var i = 0; i < stopRows.length; i++) {
      final sr = stopRows[i];
      final stopName = sr['stop_name']?.toString() ?? '';
      stops.add({
        'route_stop_id': int.parse(sr['route_stop_id'].toString()),
        'stop_order': int.parse(sr['stop_order'].toString()),
        'stop_name': stopName,
        'scheduled_arrival': sr['arrival_time_formatted']?.toString() ?? '',
        'scheduled_arrival_24h': sr['arrival_time_24h']?.toString() ?? '',
        'is_student_pickup': selectedStop.isNotEmpty && stopName.trim().toLowerCase() == selectedStop,
        'is_start': i == 0,
        'is_end': i == stopRows.length - 1,
      });
    }

    return jsonResponse({
      'schedule': {
        'schedule_id': 0,
        'bus_id': bid,
        'bus_number': busRow['bus_number']?.toString() ?? '',
        'registration_number': busRow['registration_number']?.toString() ?? '',
        'model_name': busRow['model_name']?.toString() ?? '',
        'driver_name': busRow['driver_name']?.toString(),
        'route_id': int.parse(busRow['route_id'].toString()),
        'route_name': busRow['route_name']?.toString() ?? '',
        'direction': busRow['direction']?.toString() ?? 'GMIT Campus Route',
        'shift_period': 'MORNING',
        'shift_number': 1,
        'shift_label': 'Assigned Route',
        'schedule_type': 'ASSIGNED ROUTE',
      },
      'selected_stop_name': profileRow?['selected_stop_name']?.toString(),
      'today': _istTodayInfo(),
      'stops': stops,
    });
  });

  // GET /api/student/schedules/<id> — Full ordered stop-wise fixed timetable for a bus schedule
  router.get('/schedules/<id|[0-9]+>', (Request request, String id) async {
    final authErr = checkRole(request, ['STUDENT']);
    if (authErr != null) return authErr;
    final student = getCurrentUser(request)!;

    final scheduleId = int.tryParse(id) ?? 0;
    final schedRow = await DB.queryOne('''
      SELECT bs.id AS schedule_id,
             bs.shift_period,
             bs.shift_number,
             b.id AS bus_id,
             b.bus_number,
             b.registration_number,
             b.model_name,
             drv.full_name AS driver_name,
             br.id AS route_id,
             br.route_name,
             br.direction
      FROM bus_schedules bs
      INNER JOIN buses b ON bs.bus_id = b.id
      LEFT JOIN users drv ON b.assigned_driver_id = drv.id
      INNER JOIN bus_routes br ON bs.route_id = br.id
      WHERE bs.id = :sid AND bs.is_active = 1
    ''', {'sid': scheduleId});

    if (schedRow == null) {
      return errorResponse('Bus schedule not found.', statusCode: 404);
    }

    final profileRow = await DB.queryOne(
      'SELECT selected_stop_name FROM student_profiles WHERE user_id = :uid',
      {'uid': student.id},
    );
    final selectedStop = (profileRow?['selected_stop_name']?.toString() ?? '').trim().toLowerCase();

    final stopRows = await DB.queryRows('''
      SELECT rs.id AS route_stop_id,
             rs.stop_order,
             rs.stop_name,
             TIME_FORMAT(st.arrival_time, '%H:%i:%s') AS arrival_time_24h,
             TIME_FORMAT(st.arrival_time, '%h:%i %p') AS arrival_time_formatted
      FROM route_stops rs
      INNER JOIN bus_schedule_stop_times st
        ON st.route_stop_id = rs.id AND st.schedule_id = :sid
      WHERE rs.route_id = :rid
      ORDER BY rs.stop_order ASC
    ''', {
      'sid': scheduleId,
      'rid': int.parse(schedRow['route_id'].toString()),
    });

    final stops = <Map<String, dynamic>>[];
    for (var i = 0; i < stopRows.length; i++) {
      final sr = stopRows[i];
      final stopName = sr['stop_name']?.toString() ?? '';
      stops.add({
        'route_stop_id': int.parse(sr['route_stop_id'].toString()),
        'stop_order': int.parse(sr['stop_order'].toString()),
        'stop_name': stopName,
        'scheduled_arrival': sr['arrival_time_formatted']?.toString() ?? '',
        'scheduled_arrival_24h': sr['arrival_time_24h']?.toString() ?? '',
        'is_student_pickup': selectedStop.isNotEmpty && stopName.trim().toLowerCase() == selectedStop,
        'is_start': i == 0,
        'is_end': i == stopRows.length - 1,
      });
    }

    final period = schedRow['shift_period']?.toString() ?? 'MORNING';
    final snum = int.tryParse(schedRow['shift_number']?.toString() ?? '1') ?? 1;

    return jsonResponse({
      'schedule': {
        'schedule_id': scheduleId,
        'bus_id': int.parse(schedRow['bus_id'].toString()),
        'bus_number': schedRow['bus_number']?.toString() ?? '',
        'registration_number': schedRow['registration_number']?.toString() ?? '',
        'model_name': schedRow['model_name']?.toString() ?? '',
        'driver_name': schedRow['driver_name']?.toString(),
        'route_id': int.parse(schedRow['route_id'].toString()),
        'route_name': schedRow['route_name']?.toString() ?? '',
        'direction': schedRow['direction']?.toString() ?? 'GMIT Campus Route',
        'shift_period': period,
        'shift_number': snum,
        'shift_label': '${period == 'MORNING' ? 'Morning' : 'Evening'} • Shift $snum',
        'schedule_type': 'FIXED TIMETABLE',
      },
      'selected_stop_name': profileRow?['selected_stop_name']?.toString(),
      'today': _istTodayInfo(),
      'stops': stops,
    });
  });

  return router;
}
