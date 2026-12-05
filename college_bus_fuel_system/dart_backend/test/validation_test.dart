import 'dart:convert';
import 'dart:io';
import 'package:college_bus_fuel_backend/config.dart';
import 'package:college_bus_fuel_backend/db.dart';

void main() async {
  print('====================================================');
  print('GOVERNANCE, SECURITY & EDGE-CASE VALIDATION TESTS');
  print('Target: http://127.0.0.1:5000');
  print('====================================================\n');

  AppConfig.load();
  await DB.init();

  final client = HttpClient();
  int passed = 0;
  int failed = 0;

  int? testDriverId;
  int? testBusId;
  final createdTicketIds = <int>[];
  final createdRecordIds = <int>[];

  void reportResult(String testName, bool success, [String? details]) {
    if (success) {
      passed++;
      print('  [PASS] $testName');
    } else {
      failed++;
      print('  [FAIL] $testName - ${details ?? ""}');
    }
  }

  Future<Map<String, dynamic>> req({
    required String method,
    required String path,
    Map<String, dynamic>? body,
    String? rawBody,
    String? token,
  }) async {
    final uri = Uri.parse('http://127.0.0.1:5000$path');
    final request = await client.openUrl(method, uri);
    request.headers.set('content-type', 'application/json; charset=utf-8');
    if (token != null) request.headers.set('authorization', 'Bearer $token');
    if (rawBody != null) {
      request.add(utf8.encode(rawBody));
    } else if (body != null) {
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
    final adminLogin = await req(
      method: 'POST',
      path: '/api/auth/login',
      body: {'identifier': 'admin', 'password': 'admin123'},
    );
    final adminToken = adminLogin['body']?['access_token']?.toString();

    final bunkLogin = await req(
      method: 'POST',
      path: '/api/auth/login',
      body: {'identifier': 'bunk_ioc_test', 'password': 'Bunk@2026'},
    );
    final bunkToken = bunkLogin['body']?['access_token']?.toString();

    // Isolated test driver + bus
    final uniqueTag = DateTime.now().millisecondsSinceEpoch;
    final drvRes = await req(
      method: 'POST',
      path: '/api/users',
      token: adminToken,
      body: {
        'username': 'val_drv_$uniqueTag',
        'email': 'val_drv_$uniqueTag@gmu.ac.in',
        'full_name': 'Validation Test Driver',
        'phone_number': '9999900002',
        'role': 'DRIVER',
        'password': 'ValPass@2026',
      },
    );
    testDriverId = drvRes['body']?['user']?['id'] as int?;
    final drvLogin = await req(
      method: 'POST',
      path: '/api/auth/login',
      body: {'identifier': 'val_drv_$uniqueTag', 'password': 'ValPass@2026'},
    );
    final driverToken = drvLogin['body']?['access_token']?.toString();

    final busRes = await req(
      method: 'POST',
      path: '/api/buses',
      token: adminToken,
      body: {
        'bus_number': 'BUS-V$uniqueTag'.substring(0, 12),
        'registration_number': 'KA-99-VL-${uniqueTag % 10000}',
        'model_name': 'Validation Bus',
        'fuel_tank_capacity': 120.0,
        'fuel_type': 'DIESEL',
        'current_odometer': 5000.0,
        'status': 'ACTIVE',
        'assigned_driver_id': testDriverId,
        'bus_route': 'GMIT – Alur Route',
      },
    );
    testBusId = busRes['body']?['bus']?['id'] as int?;

    // 1. Strict RBAC checks
    final bunkUsers = await req(method: 'GET', path: '/api/users', token: bunkToken);
    reportResult('RBAC: Bunk denied /api/users (403)', bunkUsers['statusCode'] == 403);

    final bunkAudit = await req(method: 'GET', path: '/api/audit-logs', token: bunkToken);
    reportResult('RBAC: Bunk denied /api/audit-logs (403)', bunkAudit['statusCode'] == 403);

    final bunkDriverRecs = await req(method: 'GET', path: '/api/drivers/$testDriverId/records', token: bunkToken);
    reportResult('RBAC: Bunk denied /api/drivers/<id>/records (403)', bunkDriverRecs['statusCode'] == 403);

    final drvBunk = await req(method: 'GET', path: '/api/bunk/verify-ticket/dummy', token: driverToken);
    reportResult('RBAC: Driver denied /api/bunk/* (403)', drvBunk['statusCode'] == 403);

    final drvApprove = await req(method: 'POST', path: '/api/tickets/1/approve', token: driverToken);
    reportResult('RBAC: Driver denied ticket approval (403)', drvApprove['statusCode'] == 403);

    // 2. Malformed JSON & Invalid Route checks
    final badJsonBus = await req(method: 'POST', path: '/api/buses', token: adminToken, rawBody: '{not-valid-json');
    reportResult('Malformed JSON returns 400 (not 500)', badJsonBus['statusCode'] == 400);

    final badRouteBus = await req(
      method: 'POST',
      path: '/api/buses',
      token: adminToken,
      body: {'bus_number': 'BAD-R', 'registration_number': 'KA-00-BAD-1', 'bus_route': 'Fake Unknown Route'},
    );
    reportResult('Unconfigured bus route rejected (400)', badRouteBus['statusCode'] == 400);

    // 3. Ticket Validation Rules
    final badFuel = await req(
      method: 'POST',
      path: '/api/tickets',
      token: driverToken,
      body: {'bus_id': testBusId, 'fuel_type': 'PETROL', 'requested_litres': 20.0},
    );
    reportResult('Incompatible fuel type rejected (400)', badFuel['statusCode'] == 400);

    final overCap = await req(
      method: 'POST',
      path: '/api/tickets',
      token: driverToken,
      body: {'bus_id': testBusId, 'fuel_type': 'DIESEL', 'requested_litres': 9999.0},
    );
    reportResult('Over tank capacity rejected (400)', overCap['statusCode'] == 400);

    // 4. Ticket Rejection & Bill Blocking
    final rejTicketRes = await req(
      method: 'POST',
      path: '/api/tickets',
      token: driverToken,
      body: {'bus_id': testBusId, 'fuel_type': 'DIESEL', 'requested_litres': 25.0, 'odometer_reading': 5010.0},
    );
    final rejTicketId = rejTicketRes['body']?['ticket']?['id'] as int?;
    if (rejTicketId != null) createdTicketIds.add(rejTicketId);

    final rejNoReason = await req(
      method: 'POST',
      path: '/api/tickets/$rejTicketId/reject',
      token: adminToken,
      body: {'rejection_reason': ''},
    );
    reportResult('Ticket rejection requires reason (400)', rejNoReason['statusCode'] == 400);

    final rejOk = await req(
      method: 'POST',
      path: '/api/tickets/$rejTicketId/reject',
      token: adminToken,
      body: {'rejection_reason': 'Route cancelled'},
    );
    reportResult('Admin rejects ticket with reason (200 REJECTED)', rejOk['statusCode'] == 200 && rejOk['body']?['ticket']?['status'] == 'REJECTED');

    final billOnRej = await req(
      method: 'POST',
      path: '/api/fuel/submit',
      token: driverToken,
      body: {
        'ticket_id': rejTicketId,
        'fuel_litres': 25.0,
        'rate_per_litre': 90.0,
        'odometer_reading': 5010.0,
        'bill_image_filename': 'receipt_demo.jpg',
      },
    );
    reportResult('Bill submission against REJECTED ticket blocked (400)', billOnRej['statusCode'] == 400);

    // 5. Concurrent Dispense Race Protection + Replay Rejection + Over-Dispense Check
    final concTicketRes = await req(
      method: 'POST',
      path: '/api/tickets',
      token: driverToken,
      body: {'bus_id': testBusId, 'fuel_type': 'DIESEL', 'requested_litres': 50.0, 'odometer_reading': 5050.0},
    );
    final concTid = concTicketRes['body']?['ticket']?['id'] as int?;
    if (concTid != null) createdTicketIds.add(concTid);
    final concAppRes = await req(method: 'POST', path: '/api/tickets/$concTid/approve', token: adminToken);
    final concQr = concAppRes['body']?['ticket']?['qr_token']?.toString();

    final overDispense = await req(
      method: 'POST',
      path: '/api/bunk/confirm-dispense',
      token: bunkToken,
      body: {'qr_token': concQr, 'dispensed_litres': 55.0},
    );
    reportResult('Dispense exceeding approved quantity rejected (400)', overDispense['statusCode'] == 400);

    final parallelConfirm = await Future.wait([
      req(method: 'POST', path: '/api/bunk/confirm-dispense', token: bunkToken, body: {'qr_token': concQr, 'dispensed_litres': 48.0}),
      req(method: 'POST', path: '/api/bunk/confirm-dispense', token: bunkToken, body: {'qr_token': concQr, 'dispensed_litres': 48.0}),
    ]);
    final concCodes = parallelConfirm.map((r) => r['statusCode'] as int).toList()..sort();
    reportResult(
      'Concurrent confirm-dispense yields one 200 OK & one 409 Conflict',
      concCodes.length == 2 && concCodes[0] == 200 && concCodes[1] == 409,
      'Got: $concCodes',
    );

    final replayVerify = await req(method: 'GET', path: '/api/bunk/verify-ticket/$concQr', token: bunkToken);
    reportResult('Re-verifying fulfilled QR rejected with 409 Conflict', replayVerify['statusCode'] == 409);

    // 6. Expired & NULL-Expiry QR Rejection (410 Gone)
    final expTicketRes = await req(
      method: 'POST',
      path: '/api/tickets',
      token: driverToken,
      body: {'bus_id': testBusId, 'fuel_type': 'DIESEL', 'requested_litres': 30.0, 'odometer_reading': 5080.0},
    );
    final expTid = expTicketRes['body']?['ticket']?['id'] as int?;
    if (expTid != null) createdTicketIds.add(expTid);
    final expAppRes = await req(method: 'POST', path: '/api/tickets/$expTid/approve', token: adminToken);
    final expQr = expAppRes['body']?['ticket']?['qr_token']?.toString();

    await DB.execute('UPDATE fuel_tickets SET qr_expires_at = DATE_SUB(UTC_TIMESTAMP(), INTERVAL 1 HOUR) WHERE id = :id', {'id': expTid});
    final expVerify = await req(method: 'GET', path: '/api/bunk/verify-ticket/$expQr', token: bunkToken);
    reportResult('Expired QR verification returns 410 Gone', expVerify['statusCode'] == 410, 'Got: ${expVerify['statusCode']}');

    await DB.execute('UPDATE fuel_tickets SET qr_expires_at = NULL WHERE id = :id', {'id': expTid});
    final nullExpConfirm = await req(
      method: 'POST',
      path: '/api/bunk/confirm-dispense',
      token: bunkToken,
      body: {'qr_token': expQr, 'dispensed_litres': 30.0},
    );
    reportResult('NULL-expiry QR confirmation rejected with 410 Gone', nullExpConfirm['statusCode'] == 410);

    // 7. SQL-Injection Safe Status Filter + Historical Data Check
    final sqliTickets = await req(method: 'GET', path: "/api/tickets?status=PENDING',OR'1'='1", token: adminToken);
    reportResult('Status query parameter safely ignores malformed tokens (200)', sqliTickets['statusCode'] == 200);

    final recordsResp = await req(method: 'GET', path: '/api/fuel/records', token: adminToken);
    final allRecs = (recordsResp['body']?['records'] as List?) ?? [];
    reportResult(
      'Existing historical fuel records preserved (${allRecs.length} records)',
      recordsResp['statusCode'] == 200 && allRecs.isNotEmpty,
    );
  } catch (e, st) {
    print('Unexpected error: $e\n$st');
    failed++;
  } finally {
    try {
      for (final rid in createdRecordIds) {
        await DB.execute('DELETE FROM fuel_records WHERE id = :id', {'id': rid});
      }
      for (final tid in createdTicketIds) {
        await DB.execute("DELETE FROM audit_logs WHERE entity_type = 'FUEL_TICKET' AND entity_id = :id", {'id': tid});
        await DB.execute('DELETE FROM bunk_scanned_bills WHERE ticket_id = :id', {'id': tid});
        await DB.execute('DELETE FROM fuel_tickets WHERE id = :id', {'id': tid});
      }
      if (testBusId != null) {
        await DB.execute("DELETE FROM audit_logs WHERE entity_type = 'BUS' AND entity_id = :id", {'id': testBusId});
        await DB.execute('DELETE FROM buses WHERE id = :id', {'id': testBusId});
      }
      if (testDriverId != null) {
        await DB.execute('DELETE FROM audit_logs WHERE actor_id = :id OR (entity_type = "USER" AND entity_id = :id)', {'id': testDriverId});
        await DB.execute('DELETE FROM users WHERE id = :id', {'id': testDriverId});
      }
    } catch (cleanupErr) {
      print('[Cleanup Warning] $cleanupErr');
    }
    await DB.close();
    client.close();
  }

  print('\n====================================================');
  print('VALIDATION SUMMARY: $passed PASSED, $failed FAILED (TOTAL: ${passed + failed})');
  print('====================================================');
  if (failed > 0) exit(1);
}
