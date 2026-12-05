import 'dart:convert';
import 'dart:io';
import 'package:college_bus_fuel_backend/config.dart';
import 'package:college_bus_fuel_backend/db.dart';

const String baseUrl = 'http://127.0.0.1:5000';

Future<Map<String, dynamic>> req({
  required String method,
  required String path,
  String? token,
  Map<String, dynamic>? body,
  Map<String, String>? queryParams,
}) async {
  final uri = Uri.parse('$baseUrl$path').replace(queryParameters: queryParams);
  final client = HttpClient();
  try {
    final request = await client.openUrl(method, uri);
    request.headers.set('Content-Type', 'application/json');
    if (token != null) request.headers.set('Authorization', 'Bearer $token');
    if (body != null) request.write(jsonEncode(body));
    final response = await request.close();
    final respText = await response.transform(utf8.decoder).join();
    Map<String, dynamic> decoded = {};
    try {
      decoded = jsonDecode(respText) as Map<String, dynamic>;
    } catch (_) {}
    return {'statusCode': response.statusCode, 'body': decoded, 'raw': respText};
  } finally {
    client.close();
  }
}

void main() async {
  var passed = 0;
  var failed = 0;

  void report(String label, bool ok, [String detail = '']) {
    if (ok) {
      passed++;
      print('  [PASS] $label');
    } else {
      failed++;
      print('  [FAIL] $label ${detail.isNotEmpty ? "-> $detail" : ""}');
    }
  }

  print('====================================================');
  print('DRIVER BUS ROUTE & FLEET-STUDENT SYNC TEST');
  print('Target: $baseUrl');
  print('====================================================\n');

  AppConfig.load();
  await DB.init();

  int? driverId;
  int? studentId;
  int? busId;
  final tag = DateTime.now().millisecondsSinceEpoch % 100000;
  final driverUsername = 'drvr_$tag';
  final studentUsername = 'stur_$tag';

  try {
    // 1. Admin login
    final adminLogin = await req(
      method: 'POST',
      path: '/api/auth/login',
      body: {'identifier': 'admin', 'password': 'admin123'},
    );
    final adminToken = adminLogin['body']?['access_token']?.toString();
    report('Admin login succeeds (200)', adminLogin['statusCode'] == 200 && adminToken != null, adminLogin['raw'].toString());
    if (adminToken == null) throw Exception('Admin login failed');

    // 2. Canonical routes endpoint
    final routesRes = await req(method: 'GET', path: '/api/buses/routes', token: adminToken);
    final routesList = (routesRes['body']?['routes'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    report(
      'GET /api/buses/routes returns 12 canonical routes with ordered stops',
      routesRes['statusCode'] == 200 && routesList.length >= 12 && ((routesList.first['stops'] as List?)?.isNotEmpty ?? false),
    );

    // 3. Provision temporary DRIVER and STUDENT accounts
    final drvCreate = await req(
      method: 'POST',
      path: '/api/users',
      token: adminToken,
      body: {
        'username': driverUsername,
        'email': '$driverUsername@gmu.ac.in',
        'full_name': 'Route Test Driver',
        'phone_number': '9845099881',
        'password': 'DriverPass@${tag}1',
        'role': 'DRIVER',
      },
    );
    driverId = drvCreate['body']?['user']?['id'] as int?;
    report('Admin creates test DRIVER (201)', drvCreate['statusCode'] == 201 && driverId != null, drvCreate['raw'].toString());

    final stuCreate = await req(
      method: 'POST',
      path: '/api/users',
      token: adminToken,
      body: {
        'username': studentUsername,
        'email': '$studentUsername@gmu.ac.in',
        'full_name': 'Route Test Student',
        'phone_number': '9845099882',
        'password': 'StudentPass@${tag}1',
        'role': 'STUDENT',
      },
    );
    studentId = stuCreate['body']?['user']?['id'] as int?;
    report('Admin creates test STUDENT (201)', stuCreate['statusCode'] == 201 && studentId != null, stuCreate['raw'].toString());

    // 4. Admin creates bus assigned to Driver + Route 7 (Bhagirathi Circle)
    final busCreate = await req(
      method: 'POST',
      path: '/api/buses',
      token: adminToken,
      body: {
        'bus_number': 'DRV-$tag',
        'registration_number': 'KA-17-TR-${tag % 10000}',
        'model_name': 'Route Test Coach',
        'fuel_tank_capacity': 160.0,
        'fuel_type': 'DIESEL',
        'current_odometer': 500.0,
        'assigned_driver_id': driverId,
        'status': 'ACTIVE',
        'bus_route': 'Route 7: Bhagirathi Circle / Ramanagara Route',
      },
    );
    busId = busCreate['body']?['bus']?['id'] as int?;
    report('Admin assigns Bus to Driver & Route 7 in Fleet Management (201)', busCreate['statusCode'] == 201 && busId != null);

    // 5. Driver logs in and queries /api/buses/my-assigned and /api/buses/my-route
    final drvLogin = await req(
      method: 'POST',
      path: '/api/auth/login',
      body: {'identifier': driverUsername, 'password': 'DriverPass@${tag}1'},
    );
    final drvToken = drvLogin['body']?['access_token']?.toString();
    report('Driver logs in (200)', drvLogin['statusCode'] == 200 && drvToken != null, drvLogin['raw'].toString());

    final myAssigned = await req(method: 'GET', path: '/api/buses/my-assigned', token: drvToken);
    final assignedRoute = myAssigned['body']?['assigned_route'] as Map<String, dynamic>?;
    final drvStops = (assignedRoute?['stops'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    report(
      'Driver dashboard receives Assigned Bus Route (Route 7, 8 ordered stops, start/end & arrival times)',
      myAssigned['statusCode'] == 200 &&
          assignedRoute != null &&
          assignedRoute['route_name'].toString().contains('Bhagirathi') &&
          drvStops.length == 8 &&
          drvStops.first['is_start'] == true &&
          drvStops[1]['is_pickup_stop'] == true &&
          drvStops.last['is_end'] == true &&
          drvStops[1]['scheduled_arrival'] == '07:17 AM',
      myAssigned['raw'].toString(),
    );

    final myRouteRes = await req(method: 'GET', path: '/api/buses/my-route', token: drvToken);
    report(
      'Driver View Route endpoint /api/buses/my-route returns timeline payload',
      myRouteRes['statusCode'] == 200 && (myRouteRes['body']?['assigned_route']?['stops'] as List?)?.length == 8,
    );

    // 6. Student logs in, selects 'Bhagirathi Circle', sees Fleet-assigned bus even before Bus Schedules entry
    final stuLogin = await req(
      method: 'POST',
      path: '/api/student/login',
      body: {'identifier': studentUsername, 'password': 'StudentPass@${tag}1'},
    );
    final stuToken = stuLogin['body']?['access_token']?.toString();
    await req(method: 'PUT', path: '/api/student/pickup-stop', token: stuToken, body: {'stop_name': 'Bhagirathi Circle'});

    final stuSched1 = await req(
      method: 'GET',
      path: '/api/student/schedules',
      token: stuToken,
      queryParams: {'shift_period': 'MORNING'},
    );
    final stuBuses1 = (stuSched1['body']?['buses'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    final seesBeforeChange = stuBuses1.any((b) => b['bus_id'] == busId);
    report(
      'Student picking Bhagirathi Circle immediately sees Fleet-assigned Route 7 bus',
      seesBeforeChange,
    );

    final fleetTimeline = await req(method: 'GET', path: '/api/student/schedules/bus/$busId', token: stuToken);
    report(
      'Student can open complete vertical route timeline for Fleet-assigned bus',
      fleetTimeline['statusCode'] == 200 && (fleetTimeline['body']?['stops'] as List?)?.length == 8,
    );

    // 7. Admin changes bus route in Fleet Management to Route 3 (Belludi Route)
    final busUpdate = await req(
      method: 'PUT',
      path: '/api/buses/$busId',
      token: adminToken,
      body: {'bus_route': 'Route 3: Belludi Route'},
    );
    report('Admin updates bus route to Route 3 (Belludi) (200)', busUpdate['statusCode'] == 200);

    // Verify Driver route immediately reflects Route 3
    final drvUpdated = await req(method: 'GET', path: '/api/buses/my-route', token: drvToken);
    final drvRouteNameAfter = drvUpdated['body']?['assigned_route']?['route_name']?.toString() ?? '';
    report(
      'Driver assigned route automatically reflects Route 3 (Belludi)',
      drvRouteNameAfter.contains('Belludi'),
    );

    // Verify Student at Bhagirathi Circle NO LONGER sees bus, and at Belludi DOES see bus
    final stuAfterOldStop = await req(
      method: 'GET',
      path: '/api/student/schedules',
      token: stuToken,
      queryParams: {'shift_period': 'MORNING'},
    );
    final seesOldStop = ((stuAfterOldStop['body']?['buses'] as List?) ?? []).any((b) => b['bus_id'] == busId);

    await req(method: 'PUT', path: '/api/student/pickup-stop', token: stuToken, body: {'stop_name': 'Belludi'});
    final stuAfterNewStop = await req(
      method: 'GET',
      path: '/api/student/schedules',
      token: stuToken,
      queryParams: {'shift_period': 'MORNING'},
    );
    final seesNewStop = ((stuAfterNewStop['body']?['buses'] as List?) ?? []).any((b) => b['bus_id'] == busId);
    report(
      'Student route view syncs with Fleet change (hidden at old stop, shown at Belludi)',
      !seesOldStop && seesNewStop,
    );

    // 8. Admin creates Morning Shift 1 schedule on Route 3, deactivates it, then reactivates it
    final route3Meta = routesList.firstWhere((r) => r['route_name'].toString().contains('Belludi'));
    final route3Stops = (route3Meta['stops'] as List).cast<Map<String, dynamic>>();
    final stopTimes = [
      for (var i = 0; i < route3Stops.length; i++)
        {'route_stop_id': route3Stops[i]['id'], 'arrival_time': '07:${(10 + i).toString().padLeft(2, '0')}'}
    ];
    final createSched = await req(
      method: 'POST',
      path: '/api/schedules',
      token: adminToken,
      body: {
        'bus_id': busId,
        'route_id': route3Meta['id'],
        'shift_period': 'MORNING',
        'shift_number': 1,
        'is_active': true,
        'stop_times': stopTimes,
      },
    );
    final schedId = createSched['body']?['schedule_id'] as int?;
    report('Admin creates active Morning Shift 1 schedule on Route 3 (201)', createSched['statusCode'] == 201 && schedId != null);

    final deactRes = await req(
      method: 'PUT',
      path: '/api/schedules/$schedId',
      token: adminToken,
      body: {'is_active': false},
    );
    final stuWhileDeactive = await req(
      method: 'GET',
      path: '/api/student/schedules',
      token: stuToken,
      queryParams: {'shift_period': 'MORNING'},
    );
    final drvWhileDeactive = await req(method: 'GET', path: '/api/buses/my-route', token: drvToken);
    final hiddenWhenDeactive = ((stuWhileDeactive['body']?['buses'] as List?) ?? []).where((b) => b['bus_id'] == busId).isEmpty;
    final drvHiddenWhenDeactive = drvWhileDeactive['body']?['assigned_route'] == null && drvWhileDeactive['body']?['route_deactivated'] == true;
    report(
      'Deactivating route schedule hides it from both Student and Driver views (200)',
      deactRes['statusCode'] == 200 && hiddenWhenDeactive && drvHiddenWhenDeactive,
    );

    final reactRes = await req(
      method: 'PUT',
      path: '/api/schedules/$schedId',
      token: adminToken,
      body: {'is_active': true},
    );
    final stuAfterReactivate = await req(
      method: 'GET',
      path: '/api/student/schedules',
      token: stuToken,
      queryParams: {'shift_period': 'MORNING'},
    );
    final drvAfterReactivate = await req(method: 'GET', path: '/api/buses/my-route', token: drvToken);
    final shownWhenActive = ((stuAfterReactivate['body']?['buses'] as List?) ?? []).any((b) => b['schedule_id'] == schedId);
    final drvShownWhenActive = drvAfterReactivate['body']?['assigned_route'] != null;
    report(
      'Reactivating route schedule restores it in both Student and Driver views (200)',
      reactRes['statusCode'] == 200 && shownWhenActive && drvShownWhenActive,
    );
  } finally {
    try {
      if (busId != null) {
        await DB.execute("DELETE FROM audit_logs WHERE entity_type = 'BUS' AND entity_id = :id", {'id': busId});
        await DB.execute('DELETE FROM bus_schedules WHERE bus_id = :id', {'id': busId});
        await DB.execute('DELETE FROM buses WHERE id = :id', {'id': busId});
      }
      if (driverId != null) {
        await DB.execute("DELETE FROM audit_logs WHERE actor_id = :id OR (entity_type = 'USER' AND entity_id = :id)", {'id': driverId});
        await DB.execute('DELETE FROM users WHERE id = :id', {'id': driverId});
      }
      if (studentId != null) {
        await DB.execute("DELETE FROM audit_logs WHERE actor_id = :id OR (entity_type = 'USER' AND entity_id = :id)", {'id': studentId});
        await DB.execute('DELETE FROM student_profiles WHERE user_id = :id', {'id': studentId});
        await DB.execute('DELETE FROM users WHERE id = :id', {'id': studentId});
      }
    } catch (cleanupErr) {
      print('[Cleanup Warning] $cleanupErr');
    }
    await DB.close();
  }

  print('\n====================================================');
  print('DRIVER ROUTE SYNC SUMMARY: $passed PASSED, $failed FAILED (TOTAL: ${passed + failed})');
  print('====================================================');
  if (failed > 0) exit(1);
}
