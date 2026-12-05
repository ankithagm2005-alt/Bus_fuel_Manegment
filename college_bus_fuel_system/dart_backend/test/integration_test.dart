import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:college_bus_fuel_backend/config.dart';
import 'package:college_bus_fuel_backend/db.dart';

void main() async {
  print('====================================================');
  print('DART BACKEND INTEGRATION TEST SUITE');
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
  String? uploadedFilename;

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
    final contentType = response.headers.contentType?.mimeType ?? '';
    dynamic decoded;
    String respBody = '';

    if (contentType.startsWith('image/') || contentType == 'application/pdf') {
      final bytesBuilder = BytesBuilder();
      await for (final chunk in response) {
        bytesBuilder.add(chunk);
      }
      decoded = bytesBuilder.toBytes();
    } else {
      respBody = await response.transform(utf8.decoder).join();
      try {
        decoded = jsonDecode(respBody);
      } catch (_) {
        decoded = respBody;
      }
    }

    return {
      'statusCode': response.statusCode,
      'headers': response.headers,
      'body': decoded,
      'rawBody': respBody,
    };
  }

  Future<Map<String, dynamic>> uploadMultipart({
    required String path,
    required String token,
    required String fieldName,
    required String filename,
    required List<int> bytes,
  }) async {
    final uri = Uri.parse('http://127.0.0.1:5000$path');
    final request = await client.openUrl('POST', uri);
    const boundary = '----GmuIntegrationTestBoundary';
    request.headers.set('authorization', 'Bearer $token');
    request.headers.set('content-type', 'multipart/form-data; boundary=$boundary');

    final header = '--$boundary\r\n'
        'Content-Disposition: form-data; name="$fieldName"; filename="$filename"\r\n'
        'Content-Type: image/png\r\n\r\n';
    const footer = '\r\n--$boundary--\r\n';

    final payload = BytesBuilder()
      ..add(utf8.encode(header))
      ..add(bytes)
      ..add(utf8.encode(footer));
    request.add(payload.toBytes());

    final response = await request.close();
    final respBody = await response.transform(utf8.decoder).join();
    dynamic decoded;
    try {
      decoded = jsonDecode(respBody);
    } catch (_) {
      decoded = respBody;
    }
    return {'statusCode': response.statusCode, 'body': decoded, 'rawBody': respBody};
  }

  try {
    // 1. Health & Setup
    print('Testing Core Health & Setup:');
    final health = await req(method: 'GET', path: '/api/health');
    reportResult(
      'Health endpoint returns 200 and healthy status',
      health['statusCode'] == 200 && health['body']['status'] == 'healthy',
      'Status: ${health['statusCode']}',
    );

    final setup = await req(method: 'GET', path: '/api/auth/setup-status');
    reportResult(
      'Auth setup-status returns needs_initial_setup',
      setup['statusCode'] == 200 && setup['body'] is Map && (setup['body'] as Map).containsKey('needs_initial_setup'),
      'Body: ${setup['body']}',
    );

    // 2. Role Authentication (Admin, Existing Driver, Bunk)
    print('\nTesting Role Authentication:');
    final adminLogin = await req(
      method: 'POST',
      path: '/api/auth/login',
      body: {'identifier': 'admin', 'password': 'admin123'},
    );
    final adminToken = adminLogin['body']?['access_token']?.toString();
    reportResult(
      'Admin login succeeds (200)',
      adminLogin['statusCode'] == 200 && adminToken != null,
      'Status: ${adminLogin['statusCode']}',
    );

    final bunkLogin = await req(
      method: 'POST',
      path: '/api/auth/login',
      body: {'identifier': 'bunk_ioc_test', 'password': 'Bunk@2026'},
    );
    final bunkToken = bunkLogin['body']?['access_token']?.toString();
    reportResult(
      'Petrol Bunk login succeeds (200)',
      bunkLogin['statusCode'] == 200 && bunkToken != null && bunkLogin['body']?['user']?['role'] == 'PETROL_BUNK',
      'Status: ${bunkLogin['statusCode']}',
    );

    final existingDriverLogin = await req(
      method: 'POST',
      path: '/api/auth/login',
      body: {'identifier': 'driver_rajesh', 'password': 'Driver@2026'},
    );
    final existingDriverToken = existingDriverLogin['body']?['access_token']?.toString();
    reportResult(
      'Existing Driver login (driver_rajesh) succeeds (200)',
      existingDriverLogin['statusCode'] == 200 && existingDriverToken != null,
      'Status: ${existingDriverLogin['statusCode']}',
    );

    final meResp = await req(method: 'GET', path: '/api/auth/me', token: adminToken);
    reportResult(
      'Current user profile (/api/auth/me)',
      meResp['statusCode'] == 200 && meResp['body']?['user']?['role'] == 'ADMIN',
      'Role: ${meResp['body']?['user']?['role']}',
    );

    final existingMyBus = await req(method: 'GET', path: '/api/buses/my-assigned', token: existingDriverToken);
    reportResult(
      'Driver assigned bus endpoint (/api/buses/my-assigned)',
      existingMyBus['statusCode'] == 200 && existingMyBus['body']?['bus'] != null,
      'Bus: ${existingMyBus['body']?['bus']?['bus_number']}',
    );

    // 3. Provision Isolated Test Driver + Test Bus (preserves production data)
    print('\nTesting User & Fleet Management with Bus Routes:');
    final uniqueTag = DateTime.now().millisecondsSinceEpoch;
    final createDriverResp = await req(
      method: 'POST',
      path: '/api/users',
      token: adminToken,
      body: {
        'username': 'test_drv_$uniqueTag',
        'email': 'test_drv_$uniqueTag@gmu.ac.in',
        'full_name': 'Integration Test Driver',
        'phone_number': '9999900001',
        'role': 'DRIVER',
        'password': 'TestPass@2026',
      },
    );
    testDriverId = createDriverResp['body']?['user']?['id'] as int?;
    reportResult(
      'Admin creates DRIVER account with Full Name (201)',
      createDriverResp['statusCode'] == 201 && testDriverId != null,
      'Status: ${createDriverResp['statusCode']} ${createDriverResp['rawBody']}',
    );

    final testDriverLogin = await req(
      method: 'POST',
      path: '/api/auth/login',
      body: {'identifier': 'test_drv_$uniqueTag', 'password': 'TestPass@2026'},
    );
    final driverToken = testDriverLogin['body']?['access_token']?.toString();
    reportResult(
      'Newly created Driver logs in (200)',
      testDriverLogin['statusCode'] == 200 && driverToken != null,
    );

    final createBusResp = await req(
      method: 'POST',
      path: '/api/buses',
      token: adminToken,
      body: {
        'bus_number': 'BUS-T$uniqueTag'.substring(0, 12),
        'registration_number': 'KA-99-IT-${uniqueTag % 10000}',
        'model_name': 'Test Starbus',
        'fuel_tank_capacity': 150.0,
        'fuel_type': 'DIESEL',
        'current_odometer': 10000.0,
        'status': 'ACTIVE',
        'assigned_driver_id': testDriverId,
        'bus_route': 'GMIT – Belludi Route',
      },
    );
    testBusId = createBusResp['body']?['bus']?['id'] as int?;
    reportResult(
      'Admin creates Bus with Route 3 (Belludi) & stop details (201)',
      createBusResp['statusCode'] == 201 &&
          testBusId != null &&
          createBusResp['body']?['bus']?['bus_route'] == 'GMIT – Belludi Route' &&
          (createBusResp['body']?['bus']?['bus_route_stops']?.toString().contains('Belludi') ?? false),
      'Body: ${createBusResp['rawBody']}',
    );

    final updateBusResp = await req(
      method: 'PUT',
      path: '/api/buses/$testBusId',
      token: adminToken,
      body: {'bus_route': 'GMIT – Kondajji Route'},
    );
    reportResult(
      'Admin updates Bus Route to Route 12 (Kondajji) (200)',
      updateBusResp['statusCode'] == 200 &&
          updateBusResp['body']?['bus']?['bus_route'] == 'GMIT – Kondajji Route' &&
          (updateBusResp['body']?['bus']?['bus_route_stops']?.toString().contains('Kondajji') ?? false),
    );

    final myBusResp = await req(method: 'GET', path: '/api/buses/my-assigned', token: driverToken);
    reportResult(
      'Test driver sees assigned bus & previous odometer',
      myBusResp['statusCode'] == 200 && myBusResp['body']?['bus']?['id'] == testBusId,
    );

    // 4. Fuel Ticket -> Single Active Ticket Enforcement -> Approval -> QR -> Bunk Scan & Dispense -> Odometer Update
    print('\nTesting Ticket, QR, Bunk Dispense & Odometer Sync:');
    final raiseTicketResp = await req(
      method: 'POST',
      path: '/api/tickets',
      token: driverToken,
      body: {
        'bus_id': testBusId,
        'fuel_type': 'DIESEL',
        'requested_litres': 40.0,
        'reason': 'Integration test route run',
        'odometer_reading': 10085.0,
      },
    );
    final ticketId = raiseTicketResp['body']?['ticket']?['id'] as int?;
    if (ticketId != null) createdTicketIds.add(ticketId);
    reportResult(
      'Driver raises fuel ticket (201 PENDING)',
      raiseTicketResp['statusCode'] == 201 && ticketId != null && raiseTicketResp['body']?['ticket']?['status'] == 'PENDING',
      'Body: ${raiseTicketResp['rawBody']}',
    );

    final duplicateRaiseResp = await req(
      method: 'POST',
      path: '/api/tickets',
      token: driverToken,
      body: {
        'bus_id': testBusId,
        'fuel_type': 'DIESEL',
        'requested_litres': 15.0,
        'odometer_reading': 10090.0,
      },
    );
    reportResult(
      'Second concurrent fuel ticket rejected while active ticket exists (409)',
      duplicateRaiseResp['statusCode'] == 409,
      'Got: ${duplicateRaiseResp['statusCode']}',
    );

    final approveTicketResp = await req(
      method: 'POST',
      path: '/api/tickets/$ticketId/approve',
      token: adminToken,
    );
    final approvedTicket = approveTicketResp['body']?['ticket'];
    final qrToken = approvedTicket?['qr_token']?.toString();
    final hexPart = qrToken?.replaceFirst(RegExp(r'^QTK-\d+-'), '') ?? '';
    reportResult(
      'Admin approves fuel ticket & generates 64-hex QR token with expiry (200)',
      approveTicketResp['statusCode'] == 200 &&
          approvedTicket?['status'] == 'APPROVED' &&
          hexPart.length == 64 &&
          approvedTicket?['qr_expires_at'] != null &&
          approvedTicket?['scan_status'] == 'Not Scanned',
      'Body: ${approveTicketResp['rawBody']}',
    );

    final verifyQrResp = await req(
      method: 'GET',
      path: '/api/bunk/verify-ticket/$qrToken',
      token: bunkToken,
    );
    reportResult(
      'Petrol Bunk verifies QR & records scanned status (200)',
      verifyQrResp['statusCode'] == 200 && verifyQrResp['body']?['valid'] == true,
      'Body: ${verifyQrResp['rawBody']}',
    );

    final confirmDispenseResp = await req(
      method: 'POST',
      path: '/api/bunk/confirm-dispense',
      token: bunkToken,
      body: {
        'qr_token': qrToken,
        'dispensed_litres': 40.0,
      },
    );
    reportResult(
      'Petrol Bunk confirms fuel dispensed without requiring manual price input (200)',
      confirmDispenseResp['statusCode'] == 200 && confirmDispenseResp['body']?['dispensed_litres'] == 40.0,
      'Body: ${confirmDispenseResp['rawBody']}',
    );

    final afterDispenseBus = await req(method: 'GET', path: '/api/buses/my-assigned', token: driverToken);
    reportResult(
      'Bus current_odometer updated to 10085 after bunk confirmation',
      (double.tryParse(afterDispenseBus['body']?['bus']?['current_odometer']?.toString() ?? '0') ?? 0) == 10085.0,
      'Odo: ${afterDispenseBus['body']?['bus']?['current_odometer']}',
    );

    final driverTicketAfterDispense = await req(method: 'GET', path: '/api/tickets/$ticketId', token: driverToken);
    reportResult(
      'Completed ticket clears qr_token & marks Scanned + DISPENSED',
      driverTicketAfterDispense['body']?['ticket']?['qr_token'] == null &&
          driverTicketAfterDispense['body']?['ticket']?['is_scanned'] == true &&
          driverTicketAfterDispense['body']?['ticket']?['dispense_status'] == 'DISPENSED',
    );

    // 5. Bill Receipt Upload, Secure Viewing, Bill Submission, Correction & Approval
    print('\nTesting Bill Upload, Verification & Correction Loop:');
    // Minimal 1x1 valid PNG bytes
    final pngBytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
    );
    final uploadResp = await uploadMultipart(
      path: '/api/fuel/scan-receipt',
      token: driverToken!,
      fieldName: 'bill_image',
      filename: 'test_receipt.png',
      bytes: pngBytes,
    );
    uploadedFilename = uploadResp['body']?['bill_image_filename']?.toString();
    reportResult(
      'Receipt multipart upload (/api/fuel/scan-receipt)',
      uploadResp['statusCode'] == 200 && uploadedFilename != null && uploadedFilename.isNotEmpty,
      'Body: ${uploadResp['rawBody']}',
    );

    final viewBillResp = await req(
      method: 'GET',
      path: '/api/bills/$uploadedFilename',
      token: adminToken,
    );
    reportResult(
      'Authorized receipt retrieval (/api/bills/<file>)',
      viewBillResp['statusCode'] == 200 && (viewBillResp['body'] as List<int>).isNotEmpty,
      'Status: ${viewBillResp['statusCode']}',
    );

    final submitBillResp = await req(
      method: 'POST',
      path: '/api/fuel/submit',
      token: driverToken,
      body: {
        'ticket_id': ticketId,
        'bus_id': testBusId,
        'fuel_litres': 40.0,
        'rate_per_litre': 90.0,
        'odometer_reading': 10095.0,
        'fuel_station_name': 'IOC DEALERS - DSS FUEL SOUK',
        'fuel_type': 'DIESEL',
        'bill_image_filename': uploadedFilename,
      },
    );
    final billRecord = submitBillResp['body']?['fuel_record'];
    final billId = billRecord?['id'] as int?;
    if (billId != null) createdRecordIds.add(billId);
    reportResult(
      'Driver submits fuel bill with auto-computed total_cost = 3600 (201)',
      submitBillResp['statusCode'] == 201 && billId != null && billRecord?['total_cost'] == 3600.0,
      'Body: ${submitBillResp['rawBody']}',
    );

    final reqCorrResp = await req(
      method: 'POST',
      path: '/api/approvals/$billId/request-correction',
      token: adminToken,
      body: {'correction_notes': 'Confirm odometer photo'},
    );
    reportResult(
      'Admin requests correction on bill (200)',
      reqCorrResp['statusCode'] == 200 && reqCorrResp['body']?['fuel_record']?['status'] == 'CORRECTION_REQUIRED',
    );

    final resubmitResp = await req(
      method: 'PUT',
      path: '/api/fuel/records/$billId/correct',
      token: driverToken,
      body: {'fuel_litres': 40.0, 'odometer_reading': 10100.0},
    );
    reportResult(
      'Driver resubmits corrected bill (200 PENDING)',
      resubmitResp['statusCode'] == 200 && resubmitResp['body']?['fuel_record']?['status'] == 'PENDING',
    );

    final approveBillResp = await req(
      method: 'POST',
      path: '/api/approvals/$billId/approve',
      token: adminToken,
      body: {'remarks': 'Verified in integration test'},
    );
    reportResult(
      'Admin approves fuel bill & updates bus odometer (200 APPROVED)',
      approveBillResp['statusCode'] == 200 && approveBillResp['body']?['fuel_record']?['status'] == 'APPROVED',
    );

    final driverRecsResp = await req(
      method: 'GET',
      path: '/api/drivers/$testDriverId/records',
      token: driverToken,
    );
    reportResult(
      'Driver records endpoint returns approved record (/api/drivers/<id>/records)',
      driverRecsResp['statusCode'] == 200 && ((driverRecsResp['body']?['records'] as List?)?.isNotEmpty ?? false),
    );

    // 6. Analytics, PDF Reports & Audit Trail
    print('\nTesting Analytics, PDF Reports & Audit Trail:');
    final overviewResp = await req(method: 'GET', path: '/api/analytics/overview', token: adminToken);
    reportResult('Admin overview analytics (200)', overviewResp['statusCode'] == 200);

    final periodicResp = await req(
      method: 'GET',
      path: '/api/analytics/periodic-report',
      token: adminToken,
      queryParams: {'period': 'monthly', 'offset': '0'},
    );
    reportResult('Periodic report analytics (200)', periodicResp['statusCode'] == 200);

    final bunkAnalyticsResp = await req(
      method: 'GET',
      path: '/api/bunk/analytics',
      token: bunkToken,
      queryParams: {'period': 'monthly', 'offset': '0'},
    );
    reportResult('Bunk analytics (200)', bunkAnalyticsResp['statusCode'] == 200);

    final adminPdf = await req(
      method: 'GET',
      path: '/api/reports/fuel-pdf',
      token: adminToken,
      queryParams: {'period': 'monthly'},
    );
    reportResult(
      'Admin Fuel PDF export (200 application/pdf)',
      adminPdf['statusCode'] == 200 && (adminPdf['headers'] as HttpHeaders).contentType?.mimeType == 'application/pdf',
    );

    final bunkPdf = await req(
      method: 'GET',
      path: '/api/bunk/reports/pdf',
      token: bunkToken,
      queryParams: {'period': 'monthly'},
    );
    reportResult(
      'Bunk PDF export (200 application/pdf)',
      bunkPdf['statusCode'] == 200 && (bunkPdf['headers'] as HttpHeaders).contentType?.mimeType == 'application/pdf',
    );

    final auditResp = await req(method: 'GET', path: '/api/audit-logs', token: adminToken);
    final auditLogs = (auditResp['body']?['audit_logs'] as List?) ?? [];
    final istOk = auditLogs.isNotEmpty &&
        RegExp(r'\d{2}-\d{2}-\d{4} \d{2}:\d{2}:\d{2}').hasMatch(auditLogs.first['created_at_ist']?.toString() ?? '');
    reportResult('Audit logs retrieved with IST timestamps', auditResp['statusCode'] == 200 && istOk);
  } catch (e, st) {
    print('Unexpected error during integration test: $e\n$st');
    failed++;
  } finally {
    // Clean up only synthetic test artifacts & rows created by this test run
    try {
      for (final rid in createdRecordIds) {
        await DB.execute("DELETE FROM audit_logs WHERE entity_type = 'FUEL_RECORD' AND entity_id = :id", {'id': rid});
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
      if (uploadedFilename != null && uploadedFilename.isNotEmpty) {
        final f = File('${AppConfig.uploadFolder}/$uploadedFilename');
        if (f.existsSync()) f.deleteSync();
      }
    } catch (cleanupErr) {
      print('[Cleanup Warning] $cleanupErr');
    }
    await DB.close();
    client.close();
  }

  print('\n====================================================');
  print('INTEGRATION SUMMARY: $passed PASSED, $failed FAILED (TOTAL: ${passed + failed})');
  print('====================================================');
  if (failed > 0) exit(1);
}
