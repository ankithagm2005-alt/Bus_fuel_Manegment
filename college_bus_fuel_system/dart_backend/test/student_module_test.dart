import 'dart:convert';
import 'dart:io';
import 'package:college_bus_fuel_backend/config.dart';
import 'package:college_bus_fuel_backend/db.dart';

void main() async {
  print('====================================================');
  print('STUDENT MODULE END-TO-END VERIFICATION SUITE');
  print('Target: http://127.0.0.1:5000');
  print('====================================================\n');

  AppConfig.load();
  await DB.init();

  final client = HttpClient();
  int passed = 0;
  int failed = 0;

  int? testStudentId;
  int? testBusId;
  int? testBusId2;
  final createdScheduleIds = <int>[];

  void report(String name, bool ok, [String details = '']) {
    if (ok) {
      passed++;
      print('  [PASS] $name');
    } else {
      failed++;
      print('  [FAIL] $name ${details.isNotEmpty ? "- $details" : ""}');
    }
  }

  Future<Map<String, dynamic>> req({
    required String method,
    required String path,
    Map<String, dynamic>? body,
    String? token,
    Map<String, String>? queryParams,
  }) async {
    var uri = Uri.parse('http://127.0.0.1:5000$path');
    if (queryParams != null) {
      uri = uri.replace(queryParameters: queryParams);
    }
    final request = await client.openUrl(method, uri);
    request.headers.set('content-type', 'application/json; charset=utf-8');
    if (token != null) {
      request.headers.set('authorization', 'Bearer $token');
    }
    if (body != null) {
      request.add(utf8.encode(jsonEncode(body)));
    }
    final response = await request.close();
    final respBody = await response.transform(utf8.decoder).join();
    dynamic decoded;
    try {
      decoded = jsonDecode(respBody);
    } catch (_) {
      decoded = respBody;
    }
    return {'statusCode': response.statusCode, 'body': decoded, 'raw': respBody};
  }

  try {
    // 1. Admin login to provision test student + test bus + fixed schedules
    final adminLogin = await req(
      method: 'POST',
      path: '/api/auth/login',
      body: {'identifier': 'admin', 'password': 'admin123'},
    );
    final adminToken = adminLogin['body']?['access_token']?.toString();
    report('Admin login succeeds (200)', adminLogin['statusCode'] == 200 && adminToken != null);

    // Check demo student login works too
    final demoStudentLogin = await req(
      method: 'POST',
      path: '/api/student/login',
      body: {'identifier': 'student_demo', 'password': 'Student@2026'},
    );
    report(
      'Demo student account login succeeds (/api/student/login)',
      demoStudentLogin['statusCode'] == 200 && demoStudentLogin['body']?['user']?['role'] == 'STUDENT',
    );

    // Provision isolated test student
    final tag = DateTime.now().millisecondsSinceEpoch;
    final studentUsername = 'test_stu_$tag';
    final createStu = await req(
      method: 'POST',
      path: '/api/users',
      token: adminToken,
      body: {
        'username': studentUsername,
        'email': '$studentUsername@gmu.ac.in',
        'full_name': 'Priya Nair (Test Student)',
        'phone_number': '9845099887',
        'role': 'STUDENT',
        'password': 'StuPass@2026',
      },
    );
    testStudentId = createStu['body']?['user']?['id'] as int?;
    report(
      'Admin provisions STUDENT user account (201)',
      createStu['statusCode'] == 201 && testStudentId != null,
      createStu['raw'].toString(),
    );

    // Separate Login Enforcement
    final stuOnMainLogin = await req(
      method: 'POST',
      path: '/api/auth/login',
      body: {'identifier': studentUsername, 'password': 'StuPass@2026'},
    );
    report(
      'Student blocked from non-student /api/auth/login (403)',
      stuOnMainLogin['statusCode'] == 403,
    );

    final adminOnStudentLogin = await req(
      method: 'POST',
      path: '/api/student/login',
      body: {'identifier': 'admin', 'password': 'admin123'},
    );
    report(
      'Non-student (Admin) blocked from /api/student/login (403)',
      adminOnStudentLogin['statusCode'] == 403,
    );

    // Step 1: Student logs in via dedicated endpoint
    final stuLogin = await req(
      method: 'POST',
      path: '/api/student/login',
      body: {'identifier': studentUsername, 'password': 'StuPass@2026'},
    );
    final stuToken = stuLogin['body']?['access_token']?.toString();
    report(
      'Step 1: Student logs in via /api/student/login (200)',
      stuLogin['statusCode'] == 200 && stuToken != null && stuLogin['body']?['user']?['role'] == 'STUDENT',
    );

    // Role Isolation Checks
    final stuAccessUsers = await req(method: 'GET', path: '/api/users', token: stuToken);
    report('Security: Student denied /api/users (403)', stuAccessUsers['statusCode'] == 403);

    final stuAccessTickets = await req(method: 'GET', path: '/api/tickets', token: stuToken);
    report('Security: Student denied /api/tickets (403)', stuAccessTickets['statusCode'] == 403);

    final stuAccessBuses = await req(method: 'GET', path: '/api/buses', token: stuToken);
    report('Security: Student denied /api/buses (403)', stuAccessBuses['statusCode'] == 403);

    final stuAccessSchedulesAdmin = await req(method: 'GET', path: '/api/schedules', token: stuToken);
    report('Security: Student denied Admin /api/schedules (403)', stuAccessSchedulesAdmin['statusCode'] == 403);

    // Step 2: Student Dashboard profile check
    final stuMe = await req(method: 'GET', path: '/api/student/me', token: stuToken);
    report(
      'Step 2: Student Dashboard /api/student/me returns today IST date & day',
      stuMe['statusCode'] == 200 && (stuMe['body']?['today']?['full_date_label']?.toString().isNotEmpty ?? false),
    );

    // Admin creates an isolated Bus + 2 Fixed Schedules (Morning Shift 1 on Route 7 using real 7:00-7:50 AM times, Evening Shift 1 on Route 3)
    final busRes = await req(
      method: 'POST',
      path: '/api/buses',
      token: adminToken,
      body: {
        'bus_number': 'BUS-S$tag'.substring(0, 12),
        'registration_number': 'KA-99-ST-${tag % 10000}',
        'model_name': 'Student Route Test Bus',
        'fuel_tank_capacity': 150.0,
        'fuel_type': 'DIESEL',
        'current_odometer': 1000.0,
        'status': 'ACTIVE',
        'bus_route': 'GMIT – Bhagirathi Circle / Ramanagara Route',
      },
    );
    testBusId = busRes['body']?['bus']?['id'] as int?;

    final schedOverview = await req(method: 'GET', path: '/api/schedules', token: adminToken);
    final routesList = (schedOverview['body']?['routes'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    final route7 = routesList.firstWhere((r) => r['route_name'].toString().contains('Bhagirathi'));
    final route7Stops = (route7['stops'] as List).cast<Map<String, dynamic>>();
    final route7StopTimes = route7Stops.map((s) {
      return {
        'route_stop_id': s['id'],
        'arrival_time': s['default_time_24h'],
      };
    }).toList();

    final createMorningSched = await req(
      method: 'POST',
      path: '/api/schedules',
      token: adminToken,
      body: {
        'bus_id': testBusId,
        'route_id': route7['id'],
        'shift_period': 'MORNING',
        'shift_number': 1,
        'stop_times': route7StopTimes,
      },
    );
    final morningSchedId = createMorningSched['body']?['schedule_id'] as int?;
    if (morningSchedId != null) createdScheduleIds.add(morningSchedId);
    report(
      'Admin creates Morning Shift 1 fixed schedule on Route 7 with documented 7:00-7:50 AM times (201)',
      createMorningSched['statusCode'] == 201 && morningSchedId != null,
      createMorningSched['raw'].toString(),
    );

    // Admin creates Evening Shift 1 schedule on Route 3 (Belludi) & a second bus on Route 4 (Guttur) so Harapanahalli Circle has 2 matching buses
    final route3 = routesList.firstWhere((r) => r['route_name'].toString().contains('Belludi'));
    final route3Stops = (route3['stops'] as List).cast<Map<String, dynamic>>();
    final route3StopTimes = <Map<String, dynamic>>[];
    for (var i = 0; i < route3Stops.length; i++) {
      final totalMins = 23 * 60 + 20 + i;
      final hh = (totalMins ~/ 60).toString().padLeft(2, '0');
      final mm = (totalMins % 60).toString().padLeft(2, '0');
      route3StopTimes.add({'route_stop_id': route3Stops[i]['id'], 'arrival_time': '$hh:$mm'});
    }
    final createEveningSched = await req(
      method: 'POST',
      path: '/api/schedules',
      token: adminToken,
      body: {
        'bus_id': testBusId,
        'route_id': route3['id'],
        'shift_period': 'EVENING',
        'shift_number': 1,
        'stop_times': route3StopTimes,
      },
    );
    final eveningSchedId = createEveningSched['body']?['schedule_id'] as int?;
    if (eveningSchedId != null) createdScheduleIds.add(eveningSchedId);
    report(
      'Admin creates Evening Shift 1 schedule on Route 3 (Belludi) (201)',
      createEveningSched['statusCode'] == 201 && eveningSchedId != null,
    );

    final busRes2 = await req(
      method: 'POST',
      path: '/api/buses',
      token: adminToken,
      body: {
        'bus_number': 'BUS-B$tag'.substring(0, 12),
        'registration_number': 'KA-99-SB-${tag % 10000}',
        'model_name': 'Student Route Test Bus 2',
        'fuel_tank_capacity': 150.0,
        'fuel_type': 'DIESEL',
        'current_odometer': 1000.0,
        'status': 'ACTIVE',
        'bus_route': 'GMIT – Guttur Route',
      },
    );
    testBusId2 = busRes2['body']?['bus']?['id'] as int?;

    final route4 = routesList.firstWhere((r) => r['route_name'].toString().contains('Guttur'));
    final route4Stops = (route4['stops'] as List).cast<Map<String, dynamic>>();
    final route4StopTimes = <Map<String, dynamic>>[];
    for (var i = 0; i < route4Stops.length; i++) {
      final totalMins = 23 * 60 + 40 + i;
      final hh = (totalMins ~/ 60).toString().padLeft(2, '0');
      final mm = (totalMins % 60).toString().padLeft(2, '0');
      route4StopTimes.add({'route_stop_id': route4Stops[i]['id'], 'arrival_time': '$hh:$mm'});
    }
    final createEveningSched2 = await req(
      method: 'POST',
      path: '/api/schedules',
      token: adminToken,
      body: {
        'bus_id': testBusId2,
        'route_id': route4['id'],
        'shift_period': 'EVENING',
        'shift_number': 2,
        'stop_times': route4StopTimes,
      },
    );
    final eveningSchedId2 = createEveningSched2['body']?['schedule_id'] as int?;
    if (eveningSchedId2 != null) createdScheduleIds.add(eveningSchedId2);
    report(
      'Admin creates Evening Shift 2 schedule on Route 4 (Guttur) (201)',
      createEveningSched2['statusCode'] == 201 && eveningSchedId2 != null,
    );

    // Step 3-5: Student opens stops list and selects 'Bhagirathi Circle'
    final stopsResp = await req(method: 'GET', path: '/api/student/stops', token: stuToken);
    final stopsList = (stopsResp['body']?['stops'] as List?) ?? [];
    report(
      'MySQL stops catalog loaded dynamically (${stopsList.length} unique stops)',
      stopsResp['statusCode'] == 200 && stopsList.any((s) => s['stop_name'] == 'Bhagirathi Circle'),
    );

    final pick1 = await req(
      method: 'PUT',
      path: '/api/student/pickup-stop',
      token: stuToken,
      body: {'stop_name': 'Bhagirathi Circle'},
    );
    report(
      'Step 5: Student selects pickup stop "Bhagirathi Circle" saved in MySQL (200)',
      pick1['statusCode'] == 200 && pick1['body']?['selected_stop_name'] == 'Bhagirathi Circle',
    );

    // Step 6-8: Query Morning Shift 1 & Morning Shift 2 & Evening Shift 1
    final m1 = await req(
      method: 'GET',
      path: '/api/student/schedules',
      token: stuToken,
      queryParams: {'shift_period': 'MORNING', 'shift_number': '1'},
    );
    final m1Buses = (m1['body']?['buses'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    final m1Hit = m1Buses.where((b) => b['schedule_id'] == morningSchedId).toList();
    report(
      'Step 6: Available bus displayed for Morning Shift 1 at Bhagirathi Circle (07:17 AM FIXED TIMETABLE)',
      m1['statusCode'] == 200 &&
          m1Hit.isNotEmpty &&
          m1Hit.first['scheduled_arrival'] == '07:17 AM' &&
          m1Hit.first['schedule_type'] == 'FIXED TIMETABLE',
      m1['raw'].toString(),
    );

    final m2 = await req(
      method: 'GET',
      path: '/api/student/schedules',
      token: stuToken,
      queryParams: {'shift_period': 'MORNING', 'shift_number': '2'},
    );
    report(
      'Step 7: Morning Shift 2 with no buses returns empty list cleanly',
      m2['statusCode'] == 200 && ((m2['body']?['buses'] as List?)?.isEmpty ?? false),
    );

    // Step 9-10: Detailed Route Timeline (View Route)
    final timelineRes = await req(method: 'GET', path: '/api/student/schedules/$morningSchedId', token: stuToken);
    final tlStops = (timelineRes['body']?['stops'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    report(
      'Step 9-10: Complete ordered stop-wise timetable returned with start, end, and student pickup stop highlighted',
      timelineRes['statusCode'] == 200 &&
          tlStops.length == 8 &&
          tlStops.first['is_start'] == true &&
          tlStops.last['is_end'] == true &&
          tlStops[1]['stop_name'] == 'Bhagirathi Circle' &&
          tlStops[1]['is_student_pickup'] == true &&
          tlStops[1]['scheduled_arrival'] == '07:17 AM',
    );

    // Step 11-12: Student changes pickup stop to 'Kalidasa Circle', then 'Belludi'
    await req(
      method: 'PUT',
      path: '/api/student/pickup-stop',
      token: stuToken,
      body: {'stop_name': 'Kalidasa Circle'},
    );
    final m1Updated = await req(
      method: 'GET',
      path: '/api/student/schedules',
      token: stuToken,
      queryParams: {'shift_period': 'MORNING', 'shift_number': '1'},
    );
    final m1UpHit = ((m1Updated['body']?['buses'] as List?) ?? []).where((b) => b['schedule_id'] == morningSchedId).toList();
    report(
      'Step 11-12a: Changing stop to Kalidasa Circle updates scheduled arrival to 07:20 AM',
      m1UpHit.isNotEmpty && m1UpHit.first['scheduled_arrival'] == '07:20 AM',
    );

    await req(
      method: 'PUT',
      path: '/api/student/pickup-stop',
      token: stuToken,
      body: {'stop_name': 'Belludi'},
    );
    final m1Belludi = await req(
      method: 'GET',
      path: '/api/student/schedules',
      token: stuToken,
      queryParams: {'shift_period': 'MORNING', 'shift_number': '1'},
    );
    final e1Belludi = await req(
      method: 'GET',
      path: '/api/student/schedules',
      token: stuToken,
      queryParams: {'shift_period': 'EVENING', 'shift_number': '1'},
    );
    final e1Hit = ((e1Belludi['body']?['buses'] as List?) ?? []).where((b) => b['schedule_id'] == eveningSchedId).toList();
    report(
      'Step 11-12b: Route-only filtering hides Morning Route 7 bus and shows Evening Route 3 bus at Belludi',
      ((m1Belludi['body']?['buses'] as List?)?.where((b) => b['schedule_id'] == morningSchedId).isEmpty ?? false) &&
          e1Hit.isNotEmpty,
    );

    // Multi-bus & NEXT BUS filtering on shared stop Harapanahalli Circle (Routes 3 & 4 pass through it; Route 7 does not)
    await req(
      method: 'PUT',
      path: '/api/student/pickup-stop',
      token: stuToken,
      body: {'stop_name': 'Harapanahalli Circle'},
    );
    final evAll = await req(
      method: 'GET',
      path: '/api/student/schedules',
      token: stuToken,
      queryParams: {'shift_period': 'EVENING'},
    );
    final evBuses = (evAll['body']?['buses'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    final matchingIds = evBuses.map((b) => b['schedule_id']).toList();
    final nextBuses = evBuses.where((b) => b['is_next_bus'] == true).toList();
    report(
      'Step 5-9: Multi-bus stop filter returns BOTH matching Evening buses (Shift 1 & Shift 2) and highlights earliest as NEXT BUS',
      evAll['statusCode'] == 200 &&
          matchingIds.contains(eveningSchedId) &&
          matchingIds.contains(eveningSchedId2) &&
          nextBuses.length == 1 &&
          nextBuses.first['schedule_id'] == eveningSchedId,
      evAll['raw'].toString(),
    );

    await req(
      method: 'PUT',
      path: '/api/student/pickup-stop',
      token: stuToken,
      body: {'stop_name': 'Belludi'},
    );

    // Step 13-14: Student logs out and logs back in -> saved stop retained in MySQL
    final relogin = await req(
      method: 'POST',
      path: '/api/student/login',
      body: {'identifier': studentUsername, 'password': 'StuPass@2026'},
    );
    final reloginToken = relogin['body']?['access_token']?.toString();
    final meAfterRelogin = await req(method: 'GET', path: '/api/student/me', token: reloginToken);
    report(
      'Step 13-14: Pickup stop "Belludi" persisted in MySQL across logout & re-login',
      relogin['statusCode'] == 200 &&
          relogin['body']?['selected_stop_name'] == 'Belludi' &&
          meAfterRelogin['body']?['selected_stop_name'] == 'Belludi',
    );
  } catch (e, st) {
    print('Unexpected error during student module test: $e\n$st');
    failed++;
  } finally {
    try {
      for (final sid in createdScheduleIds) {
        await DB.execute('DELETE FROM bus_schedules WHERE id = :id', {'id': sid});
      }
      if (testBusId2 != null) {
        await DB.execute("DELETE FROM audit_logs WHERE entity_type = 'BUS' AND entity_id = :id", {'id': testBusId2});
        await DB.execute('DELETE FROM buses WHERE id = :id', {'id': testBusId2});
      }
      if (testBusId != null) {
        await DB.execute("DELETE FROM audit_logs WHERE entity_type = 'BUS' AND entity_id = :id", {'id': testBusId});
        await DB.execute('DELETE FROM buses WHERE id = :id', {'id': testBusId});
      }
      if (testStudentId != null) {
        await DB.execute('DELETE FROM audit_logs WHERE actor_id = :id OR (entity_type = "USER" AND entity_id = :id)', {'id': testStudentId});
        await DB.execute('DELETE FROM student_profiles WHERE user_id = :id', {'id': testStudentId});
        await DB.execute('DELETE FROM users WHERE id = :id', {'id': testStudentId});
      }
    } catch (cleanupErr) {
      print('[Cleanup Warning] $cleanupErr');
    }
    await DB.close();
    client.close();
  }

  print('\n====================================================');
  print('STUDENT MODULE SUMMARY: $passed PASSED, $failed FAILED (TOTAL: ${passed + failed})');
  print('====================================================');
  if (failed > 0) exit(1);
}
