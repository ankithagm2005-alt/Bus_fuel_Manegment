import 'dart:convert';
import 'dart:io';

void main() async {
  print('====================================================');
  print('GOVERNANCE & PERMISSION VALIDATION TESTS');
  print('====================================================\n');

  final client = HttpClient();
  int passed = 0;
  int failed = 0;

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
    String? token,
  }) async {
    final uri = Uri.parse('http://127.0.0.1:5050$path');
    final request = await client.openUrl(method, uri);
    request.headers.set('content-type', 'application/json');
    if (token != null) request.headers.set('authorization', 'Bearer $token');
    if (body != null) request.write(jsonEncode(body));

    final response = await request.close();
    final respBody = await response.transform(utf8.decoder).join();
    dynamic decoded;
    try {
      decoded = jsonDecode(respBody);
    } catch (_) {
      decoded = respBody;
    }

    return {'statusCode': response.statusCode, 'body': decoded};
  }

  try {
    // Logins
    final adminLogin = await req(method: 'POST', path: '/api/auth/login', body: {'identifier': 'admin', 'password': 'admin123'});
    final adminToken = adminLogin['body']?['access_token']?.toString();

    final vcLogin = await req(method: 'POST', path: '/api/auth/login', body: {'identifier': 'vc', 'password': 'VC#123'});
    final vcToken = vcLogin['body']?['access_token']?.toString();

    final driverLogin = await req(method: 'POST', path: '/api/auth/login', body: {'identifier': 'driver1', 'password': 'DemoDriver#2026'});
    final driverToken = driverLogin['body']?['access_token']?.toString();

    // 1. Incompatible fuel type rejected
    final badFuelTypeResp = await req(
      method: 'POST',
      path: '/api/tickets',
      token: driverToken,
      body: {
        'fuel_type': 'PETROL',
        'requested_litres': 20.0,
        'reason': 'Testing incompatible fuel type rejection',
      },
    );
    reportResult('Rule 2: Incompatible fuel type is rejected (400 Bad Request)',
        badFuelTypeResp['statusCode'] == 400 && badFuelTypeResp['body']['error'].toString().contains('Incompatible fuel type'),
        'Received: ${badFuelTypeResp['body']}');

    // 2. Quantity exceeding tank capacity rejected
    final overCapacityResp = await req(
      method: 'POST',
      path: '/api/tickets',
      token: driverToken,
      body: {
        'fuel_type': 'DIESEL',
        'requested_litres': 9999.0, // Exceeds bus tank capacity (typically 150-200L)
        'reason': 'Testing over-capacity quantity rejection',
      },
    );
    reportResult('Rule 3: Requested litres exceeding tank capacity is rejected (400 Bad Request)',
        overCapacityResp['statusCode'] == 400 && overCapacityResp['body']['error'].toString().contains('exceeds fuel tank capacity'),
        'Received: ${overCapacityResp['body']}');

    // 3. Ticket rejection by VC
    final testTicketResp = await req(
      method: 'POST',
      path: '/api/tickets',
      token: driverToken,
      body: {
        'fuel_type': 'DIESEL',
        'requested_litres': 25.0,
        'reason': 'Trip to be rejected for verification',
      },
    );
    final rejectTicketId = testTicketResp['body']?['ticket']?['id'];

    final rejectWithoutReason = await req(
      method: 'POST',
      path: '/api/tickets/$rejectTicketId/reject',
      token: vcToken,
      body: {'rejection_reason': ''},
    );
    reportResult('Ticket rejection requires a rejection reason',
        rejectWithoutReason['statusCode'] == 400,
        'Received: ${rejectWithoutReason['statusCode']}');

    final rejectWithReason = await req(
      method: 'POST',
      path: '/api/tickets/$rejectTicketId/reject',
      token: vcToken,
      body: {'rejection_reason': 'Route postponed by campus administration'},
    );
    reportResult('VC successfully rejects fuel ticket with reason',
        rejectWithReason['statusCode'] == 200 && rejectWithReason['body']?['ticket']?['status'] == 'REJECTED',
        'Status: ${rejectWithReason['body']?['ticket']?['status']}');

    // 4. Submitting a bill against a REJECTED ticket must be blocked
    final billOnRejectedTicket = await req(
      method: 'POST',
      path: '/api/fuel/submit',
      token: driverToken,
      body: {
        'ticket_id': rejectTicketId,
        'fuel_litres': 25.0,
        'rate_per_litre': 92.0,
        'total_cost': 2300.0,
        'odometer_reading': 15000.0,
        'fuel_station_name': 'IOC DEALERS, DSS FUEL SOUK',
        'bill_image_filename': 'receipt_demo_demo01.jpg',
      },
    );
    reportResult('Rule 4: Submitting bill against REJECTED ticket is blocked (400 Bad Request)',
        billOnRejectedTicket['statusCode'] == 400 && billOnRejectedTicket['body']['error'].toString().contains('rejected'),
        'Received: ${billOnRejectedTicket['body']}');

    // 5. Bill Rejection by Admin & VC
    // Raise and approve a fresh ticket
    final freshTicket = await req(
      method: 'POST',
      path: '/api/tickets',
      token: driverToken,
      body: {
        'fuel_type': 'DIESEL',
        'requested_litres': 30.0,
        'reason': 'Bill rejection test ticket',
      },
    );
    final freshTid = freshTicket['body']?['ticket']?['id'];
    await req(method: 'POST', path: '/api/tickets/$freshTid/approve', token: vcToken);

    // Submit bill
    final billResp = await req(
      method: 'POST',
      path: '/api/fuel/submit',
      token: driverToken,
      body: {
        'ticket_id': freshTid,
        'fuel_litres': 30.0,
        'rate_per_litre': 92.0,
        'total_cost': 2760.0,
        'odometer_reading': 15100.0,
        'fuel_station_name': 'IOC DEALERS, DSS FUEL SOUK',
        'bill_image_filename': 'receipt_demo_demo02.jpg',
      },
    );
    final freshBillId = billResp['body']?['fuel_record']?['id'];

    // Reject bill with reason
    final billRejectResp = await req(
      method: 'POST',
      path: '/api/approvals/$freshBillId/reject',
      token: vcToken,
      body: {'rejection_reason': 'Fuel receipt amount does not match transaction log'},
    );
    reportResult('VC can reject submitted fuel bill with explanation (status: REJECTED)',
        billRejectResp['statusCode'] == 200 && billRejectResp['body']?['fuel_record']?['status'] == 'REJECTED',
        'Status: ${billRejectResp['body']?['fuel_record']?['status']}');

    // 6. Existing historical records preservation
    final recordsListResp = await req(method: 'GET', path: '/api/fuel/records', token: adminToken);
    final allRecords = (recordsListResp['body']?['records'] as List?) ?? [];
    reportResult('Rule 5: Database records preserved and readable (${allRecords.length} historical records intact)',
        recordsListResp['statusCode'] == 200 && allRecords.length >= 30,
        'Total records: ${allRecords.length}');

  } catch (e, stack) {
    print('Unexpected error: $e\n$stack');
    failed++;
  } finally {
    client.close();
  }

  print('\n====================================================');
  print('VALIDATION SUMMARY: $passed PASSED, $failed FAILED (TOTAL: ${passed + failed})');
  print('====================================================');
  if (failed > 0) exit(1);
}
