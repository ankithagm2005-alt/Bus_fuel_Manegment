import 'dart:convert';
import 'dart:io';
import 'lib/config.dart';
import 'lib/db.dart';

const baseUrl = 'http://127.0.0.1:5000/api';

Future<Map<String, dynamic>> sendRequest({
  required String method,
  required String path,
  Map<String, dynamic>? body,
  String? token,
}) async {
  final client = HttpClient();
  final uri = Uri.parse('$baseUrl$path');
  final req = await client.openUrl(method, uri);
  req.headers.set('Content-Type', 'application/json');
  if (token != null) {
    req.headers.set('Authorization', 'Bearer $token');
  }
  if (body != null) {
    req.add(utf8.encode(jsonEncode(body)));
  }
  final res = await req.close();
  final resBody = await res.transform(utf8.decoder).join();
  client.close();

  dynamic decoded;
  try {
    decoded = jsonDecode(resBody);
  } catch (_) {
    decoded = resBody;
  }

  return {
    'statusCode': res.statusCode,
    'body': decoded,
    'raw': resBody,
  };
}

void main() async {
  AppConfig.load();
  await DB.init();

  print('====================================================');
  print('  PETROL BUNK MODULE - AUTOMATED VERIFICATION SUITE');
  print('====================================================\n');

  int passed = 0;
  int failed = 0;

  void assertTest(String name, bool condition, [String details = '']) {
    if (condition) {
      print('  [PASS] $name');
      passed++;
    } else {
      print('  [FAIL] $name $details');
      failed++;
    }
  }

  // --- Step 1: Admin Login ---
  print('[1] Authenticating Admin...');
  final adminLoginRes = await sendRequest(
    method: 'POST',
    path: '/auth/login',
    body: {'identifier': 'admin', 'password': 'Admin@2026'},
  );
  assertTest('Admin login succeeds (200)', adminLoginRes['statusCode'] == 200);
  final adminToken = adminLoginRes['body']['access_token'];

  // --- Step 2: Driver Login ---
  print('\n[2] Authenticating Driver...');
  final driverLoginRes = await sendRequest(
    method: 'POST',
    path: '/auth/login',
    body: {'identifier': 'driver_rajesh', 'password': 'Driver@2026'},
  );
  assertTest('Driver login succeeds (200)', driverLoginRes['statusCode'] == 200);
  final driverToken = driverLoginRes['body']['access_token'];

  // --- TC-01: Admin Creates Station Account ---
  print('\n[TC-01] Creating PETROL_BUNK user account...');
  final bunkCreateRes = await sendRequest(
    method: 'POST',
    path: '/users',
    token: adminToken,
    body: {
      'username': 'bunk_ioc_test',
      'email': 'ioc.test@bunk.college.edu',
      'full_name': 'IOC DEALERS - DSS FUEL SOUK',
      'phone_number': '9876543210',
      'role': 'PETROL_BUNK',
      'password': 'Bunk@2026',
    },
  );
  assertTest(
    'Admin creates PETROL_BUNK account (200/201/existing)',
    bunkCreateRes['statusCode'] == 200 || bunkCreateRes['statusCode'] == 201 || bunkCreateRes['statusCode'] == 400,
  );

  // Authenticate as Bunk
  final bunkLoginRes = await sendRequest(
    method: 'POST',
    path: '/auth/login',
    body: {'identifier': 'bunk_ioc_test', 'password': 'Bunk@2026'},
  );
  assertTest('Bunk login succeeds (200)', bunkLoginRes['statusCode'] == 200);
  final bunkToken = bunkLoginRes['body']['access_token'];
  assertTest('Bunk role is PETROL_BUNK', bunkLoginRes['body']['user']['role'] == 'PETROL_BUNK');

  // --- TC-02: Strict Role Authorization ---
  print('\n[TC-02] Testing Strict Role Authorization...');
  final bunkAccessUsers = await sendRequest(
    method: 'GET',
    path: '/users',
    token: bunkToken,
  );
  assertTest('Bunk denied access to /api/users (403)', bunkAccessUsers['statusCode'] == 403);

  final bunkAccessAudit = await sendRequest(
    method: 'GET',
    path: '/audit-logs',
    token: bunkToken,
  );
  assertTest('Bunk denied access to /api/audit-logs (403)', bunkAccessAudit['statusCode'] == 403);

  final bunkAccessTicketsPost = await sendRequest(
    method: 'POST',
    path: '/tickets',
    token: bunkToken,
    body: {'bus_id': 11, 'requested_litres': 50.0},
  );
  assertTest('Bunk denied access to create tickets (403)', bunkAccessTicketsPost['statusCode'] == 403);

  final driverAccessBunk = await sendRequest(
    method: 'GET',
    path: '/bunk/verify-ticket/dummy_token',
    token: driverToken,
  );
  assertTest('Driver denied access to /api/bunk/* (403)', driverAccessBunk['statusCode'] == 403);

  // --- Step 3: Fetch Assigned Bus Dynamically ---
  final myBusRes = await sendRequest(
    method: 'GET',
    path: '/buses/my-assigned',
    token: driverToken,
  );
  final bus = myBusRes['body']['bus'];
  final busId = bus['id'];
  final odo = (double.tryParse(bus['current_odometer'].toString()) ?? 15650.0) + 15.0;

  // --- TC-03: Raise & Approve Ticket with 64-char QR Token ---
  print('\n[TC-03] Raising & Approving Ticket for QR Generation...');
  final raiseRes = await sendRequest(
    method: 'POST',
    path: '/tickets',
    token: driverToken,
    body: {
      'bus_id': busId,
      'fuel_type': 'DIESEL',
      'requested_litres': 90.0,
      'reason': 'Scheduled trip refueling test',
      'odometer_reading': odo,
    },
  );
  assertTest('Driver raises fuel ticket (90L)', raiseRes['statusCode'] == 200 || raiseRes['statusCode'] == 201, 'Response: ${raiseRes['raw']}');
  final ticketId = raiseRes['body']['ticket']['id'];

  // Admin approves ticket
  final approveRes = await sendRequest(
    method: 'POST',
    path: '/tickets/$ticketId/approve',
    token: adminToken,
  );
  assertTest('Admin approves ticket (200)', approveRes['statusCode'] == 200);
  final approvedTicket = approveRes['body']['ticket'];
  final qrToken = approvedTicket['qr_token'] as String?;
  final qrExpiresAt = approvedTicket['qr_expires_at'] as String?;
  final dispenseStatus = approvedTicket['dispense_status'];

  assertTest('QR token generated', qrToken != null && qrToken.startsWith('QTK-2026-'));
  final hexPart = qrToken?.replaceFirst(RegExp(r'^QTK-\d+-'), '') ?? '';
  assertTest('QR token contains exactly 64 hex characters (32 bytes)', hexPart.length == 64, 'Length was ${hexPart.length}');
  assertTest('QR expires_at populated', qrExpiresAt != null);
  assertTest('dispense_status is NOT_DISPENSED', dispenseStatus == 'NOT_DISPENSED');

  // --- TC-04: QR Verification by Bunk ---
  print('\n[TC-04] Bunk Verifies Ticket via QR Token...');
  final verifyRes = await sendRequest(
    method: 'GET',
    path: '/bunk/verify-ticket/$qrToken',
    token: bunkToken,
  );
  assertTest('Bunk verifies valid QR token (200)', verifyRes['statusCode'] == 200);
  final verifiedData = verifyRes['body'];
  assertTest('Verified ticket matches approved limit (90.0 L)', verifiedData['ticket']['approved_litres'] == 90.0);
  assertTest('Verified ticket references Bus BUS-101', verifiedData['ticket']['bus_number'] == 'BUS-101');

  // --- TC-05: Excessive Quantity Rejection ---
  print('\n[TC-05] Testing Excessive Quantity Rejection...');
  final excessRes = await sendRequest(
    method: 'POST',
    path: '/bunk/confirm-dispense',
    token: bunkToken,
    body: {
      'qr_token': qrToken,
      'dispensed_litres': 95.0, // > 90.0
    },
  );
  assertTest('Dispense exceeding approved litres rejected with 400', excessRes['statusCode'] == 400);

  // --- TC-06: Partial Dispense Confirmation ---
  print('\n[TC-06] Confirming Valid Dispense (88.5 L)...');
  final confirmRes = await sendRequest(
    method: 'POST',
    path: '/bunk/confirm-dispense',
    token: bunkToken,
    body: {
      'qr_token': qrToken,
      'dispensed_litres': 88.5,
    },
  );
  assertTest('Bunk confirms 88.5 L dispense (200)', confirmRes['statusCode'] == 200);
  final confirmBody = confirmRes['body'];
  assertTest('Response records 88.5 L', confirmBody['dispensed_litres'] == 88.5);
  assertTest('Response records station name', confirmBody['station_name'] == 'IOC DEALERS - DSS FUEL SOUK');

  // --- TC-07: Duplicate Scan Replay Attack Rejection ---
  print('\n[TC-07] Testing Replay Attack / Duplicate Dispense...');
  final duplicateConfirm = await sendRequest(
    method: 'POST',
    path: '/bunk/confirm-dispense',
    token: bunkToken,
    body: {
      'qr_token': qrToken,
      'dispensed_litres': 88.5,
    },
  );
  assertTest('Duplicate dispense confirmation rejected with 409 Conflict', duplicateConfirm['statusCode'] == 409);

  final duplicateVerify = await sendRequest(
    method: 'GET',
    path: '/bunk/verify-ticket/$qrToken',
    token: bunkToken,
  );
  assertTest('Re-verifying fulfilled QR returns 409 Conflict', duplicateVerify['statusCode'] == 409);

  // --- TC-08: Invalid Token Rejection ---
  print('\n[TC-08] Testing Invalid Token Handling...');
  final invalidRes = await sendRequest(
    method: 'GET',
    path: '/bunk/verify-ticket/QTK-2026-0000000000000000000000000000000000000000000000000000000000000000',
    token: bunkToken,
  );
  assertTest('Non-existent token rejected with 404 Not Found', invalidRes['statusCode'] == 404);

  // --- TC-09: Bill Submission Mismatch Rejection ---
  print('\n[TC-09] Testing Driver Bill Submission Mismatch...');
  final overBillRes = await sendRequest(
    method: 'POST',
    path: '/fuel/submit',
    token: driverToken,
    body: {
      'ticket_id': ticketId,
      'bus_id': busId,
      'fuel_litres': 90.0, // > 88.5
      'rate_per_litre': 95.0,
      'odometer_reading': odo,
      'fuel_station_name': 'IOC DEALERS - DSS FUEL SOUK',
      'bill_image_filename': 'bill_sample.jpg',
    },
  );
  assertTest('Driver bill exceeding bunk confirmed litres rejected with 400', overBillRes['statusCode'] == 400, 'Got ${overBillRes['statusCode']}: ${overBillRes['raw']}');

  // Driver submits matching bill (88.5L)
  final validBillRes = await sendRequest(
    method: 'POST',
    path: '/fuel/submit',
    token: driverToken,
    body: {
      'ticket_id': ticketId,
      'bus_id': busId,
      'fuel_litres': 88.5, // Matches confirmed
      'rate_per_litre': 95.0,
      'odometer_reading': odo,
      'fuel_station_name': 'IOC DEALERS - DSS FUEL SOUK',
      'bill_image_filename': 'bill_sample.jpg',
    },
  );
  assertTest('Driver bill matching bunk confirmed litres accepted (200/201)', validBillRes['statusCode'] == 200 || validBillRes['statusCode'] == 201, 'Got ${validBillRes['statusCode']}: ${validBillRes['raw']}');
  final billId = validBillRes['body']['fuel_record']['id'];

  // --- TC-10: Admin Correction Workflow & Correction Mismatch Rejection ---
  print('\n[TC-10] Testing Admin Correction & Correction Mismatch...');
  final reqCorrectionRes = await sendRequest(
    method: 'POST',
    path: '/approvals/$billId/request-correction',
    token: adminToken,
    body: {'correction_notes': 'Please recheck odometer reading and fuel slip.'},
  );
  assertTest('Admin requests correction on bill (200)', reqCorrectionRes['statusCode'] == 200);

  // Driver tries to resubmit with quantity exceeding bunk confirmed (89.0 L > 88.5 L)
  final invalidCorrection = await sendRequest(
    method: 'PUT',
    path: '/fuel/records/$billId/correct',
    token: driverToken,
    body: {'fuel_litres': 89.0},
  );
  assertTest('Corrected bill exceeding bunk confirmed litres rejected with 400', invalidCorrection['statusCode'] == 400);

  // Driver resubmits with valid 88.5 L
  final validCorrection = await sendRequest(
    method: 'PUT',
    path: '/fuel/records/$billId/correct',
    token: driverToken,
    body: {'fuel_litres': 88.5, 'odometer_reading': odo + 2.0},
  );
  assertTest('Valid corrected bill accepted (200)', validCorrection['statusCode'] == 200);

  // --- TC-11: Station Dispense History ---
  print('\n[TC-11] Testing Station Dispense History API...');
  final historyRes = await sendRequest(
    method: 'GET',
    path: '/bunk/history',
    token: bunkToken,
  );
  assertTest('Bunk history endpoint returns 200', historyRes['statusCode'] == 200);
  final historyList = historyRes['body']['history'] as List;
  assertTest(
    'History contains fulfilled ticket',
    historyList.any((h) => h['id'].toString() == ticketId.toString() && (double.tryParse(h['dispensed_litres'].toString()) ?? 0.0) == 88.5),
    'History list was: $historyList',
  );

  // --- TC-12: Audit Trail Verification ---
  print('\n[TC-12] Verifying BUNK_FUEL_DISPENSED in Audit Trail...');
  final auditRes = await sendRequest(
    method: 'GET',
    path: '/audit-logs',
    token: adminToken,
  );
  assertTest('Audit logs retrieved (200)', auditRes['statusCode'] == 200);
  final auditLogs = auditRes['body']['audit_logs'] as List;
  final hasBunkAudit = auditLogs.any((a) => a['action'] == 'BUNK_FUEL_DISPENSED' && a['actor_role'] == 'PETROL_BUNK');
  assertTest('Audit log contains BUNK_FUEL_DISPENSED entry by PETROL_BUNK', hasBunkAudit);

  // --- TC-13: Simultaneous Concurrency Test (Two Parallel Requests) ---
  print('\n[TC-13] Testing Simultaneous Concurrency (Race Condition)...');
  final concTicketRes = await sendRequest(
    method: 'POST',
    path: '/tickets',
    token: driverToken,
    body: {
      'bus_id': busId,
      'fuel_type': 'DIESEL',
      'requested_litres': 75.0,
      'reason': 'Concurrency stress test',
      'odometer_reading': odo + 20.0,
    },
  );
  final concTicketId = concTicketRes['body']['ticket']['id'];
  final concApproveRes = await sendRequest(
    method: 'POST',
    path: '/tickets/$concTicketId/approve',
    token: adminToken,
  );
  final concQrToken = concApproveRes['body']['ticket']['qr_token'];

  // Fire two simultaneous requests with Future.wait
  final concurrentFutures = await Future.wait([
    sendRequest(
      method: 'POST',
      path: '/bunk/confirm-dispense',
      token: bunkToken,
      body: {'qr_token': concQrToken, 'dispensed_litres': 70.0},
    ),
    sendRequest(
      method: 'POST',
      path: '/bunk/confirm-dispense',
      token: bunkToken,
      body: {'qr_token': concQrToken, 'dispensed_litres': 70.0},
    ),
  ]);

  final statusCodes = concurrentFutures.map((r) => r['statusCode']).toList()..sort();
  assertTest(
    'Simultaneous requests yield exactly one 200 OK and one 409 Conflict',
    statusCodes.length == 2 && statusCodes[0] == 200 && statusCodes[1] == 409,
    'Actual status codes: $statusCodes',
  );

  // --- TC-14: Expired QR Token Handling ---
  print('\n[TC-14] Testing Expired QR Token...');
  final expTicketRes = await sendRequest(
    method: 'POST',
    path: '/tickets',
    token: driverToken,
    body: {
      'bus_id': busId,
      'fuel_type': 'DIESEL',
      'requested_litres': 60.0,
      'reason': 'Expiry test',
      'odometer_reading': odo + 30.0,
    },
  );
  final expTicketId = expTicketRes['body']['ticket']['id'];
  final expApproveRes = await sendRequest(
    method: 'POST',
    path: '/tickets/$expTicketId/approve',
    token: adminToken,
  );
  final expQrToken = expApproveRes['body']['ticket']['qr_token'];

  // Set qr_expires_at to past timestamp in DB for test ticket
  await DB.execute('UPDATE fuel_tickets SET qr_expires_at = DATE_SUB(NOW(), INTERVAL 2 HOUR) WHERE id = :id', {'id': expTicketId});

  final expVerifyRes = await sendRequest(
    method: 'GET',
    path: '/bunk/verify-ticket/$expQrToken',
    token: bunkToken,
  );
  assertTest('Expired QR token verification returns 410 Gone', expVerifyRes['statusCode'] == 410, 'Got ${expVerifyRes['statusCode']}');

  final expConfirmRes = await sendRequest(
    method: 'POST',
    path: '/bunk/confirm-dispense',
    token: bunkToken,
    body: {'qr_token': expQrToken, 'dispensed_litres': 55.0},
  );
  assertTest('Expired QR token confirmation returns 410 Gone', expConfirmRes['statusCode'] == 410, 'Got ${expConfirmRes['statusCode']}');

  // --- TC-15: NULL Expiry Rejection ---
  print('\n[TC-15] Testing NULL Expiry Rejection...');
  await DB.execute('UPDATE fuel_tickets SET qr_expires_at = NULL WHERE id = :id', {'id': expTicketId});

  final nullExpVerify = await sendRequest(
    method: 'GET',
    path: '/bunk/verify-ticket/$expQrToken',
    token: bunkToken,
  );
  assertTest('NULL-expiry QR token verification rejected with 410 Gone', nullExpVerify['statusCode'] == 410, 'Got ${nullExpVerify['statusCode']}');

  final nullExpConfirm = await sendRequest(
    method: 'POST',
    path: '/bunk/confirm-dispense',
    token: bunkToken,
    body: {'qr_token': expQrToken, 'dispensed_litres': 55.0},
  );
  assertTest('NULL-expiry QR token confirmation rejected with 410 Gone', nullExpConfirm['statusCode'] == 410, 'Got ${nullExpConfirm['statusCode']}');

  await DB.close();

  print('\n====================================================');
  print('  TEST SUITE COMPLETED: $passed PASSED, $failed FAILED');
  print('====================================================');

  if (failed > 0) {
    exit(1);
  }
}
