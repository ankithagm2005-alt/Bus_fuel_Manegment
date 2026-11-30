import 'dart:convert';
import 'dart:io';

void main() async {
  print('====================================================');
  print('DART BACKEND INTEGRATION TEST SUITE');
  print('Target: http://127.0.0.1:5050');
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
    Map<String, String>? queryParams,
  }) async {
    var uri = Uri.parse('http://127.0.0.1:5050$path');
    if (queryParams != null) {
      uri = uri.replace(queryParameters: queryParams);
    }

    final request = await client.openUrl(method, uri);
    request.headers.set('content-type', 'application/json');
    if (token != null) {
      request.headers.set('authorization', 'Bearer $token');
    }

    if (body != null) {
      final jsonStr = jsonEncode(body);
      request.write(jsonStr);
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

  try {
    // 1. Health check
    print('Testing Core Health & Setup:');
    final health = await req(method: 'GET', path: '/api/health');
    reportResult('Health endpoint returns 200 and healthy status',
        health['statusCode'] == 200 && health['body']['status'] == 'healthy',
        'Status: ${health['statusCode']}');

    final setup = await req(method: 'GET', path: '/api/auth/setup-status');
    reportResult('Auth setup-status returns status',
        setup['statusCode'] == 200 && setup['body'].containsKey('needs_initial_setup'),
        'Body: ${setup['body']}');

    // 2. Authentication
    print('\nTesting Role Authentication:');
    final adminLogin = await req(method: 'POST', path: '/api/auth/login', body: {
      'identifier': 'admin',
      'password': 'admin123',
    });
    final adminToken = adminLogin['body']?['access_token']?.toString();
    reportResult('Admin login (admin / admin123)',
        adminLogin['statusCode'] == 200 && adminToken != null,
        'Status: ${adminLogin['statusCode']}');

    final vcLogin = await req(method: 'POST', path: '/api/auth/login', body: {
      'identifier': 'vc',
      'password': 'VC#123',
    });
    final vcToken = vcLogin['body']?['access_token']?.toString();
    reportResult('VC login (vc / VC#123)',
        vcLogin['statusCode'] == 200 && vcToken != null,
        'Status: ${vcLogin['statusCode']}');

    final driverLogin = await req(method: 'POST', path: '/api/auth/login', body: {
      'identifier': 'driver1',
      'password': 'DemoDriver#2026',
    });
    final driverToken = driverLogin['body']?['access_token']?.toString();
    reportResult('Driver login (driver1 / DemoDriver#2026)',
        driverLogin['statusCode'] == 200 && driverToken != null,
        'Status: ${driverLogin['statusCode']}');

    // 3. User profiles
    final meResp = await req(method: 'GET', path: '/api/auth/me', token: adminToken);
    reportResult('Get current user profile (/api/auth/me)',
        meResp['statusCode'] == 200 && meResp['body']?['user']?['role'] == 'ADMIN',
        'Role: ${meResp['body']?['user']?['role']}');

    // 4. Fleet & Buses
    print('\nTesting Fleet & Buses:');
    final busesResp = await req(method: 'GET', path: '/api/buses', token: adminToken);
    final busesList = (busesResp['body']?['buses'] as List?) ?? [];
    reportResult('List fleet buses (/api/buses)',
        busesResp['statusCode'] == 200 && busesList.isNotEmpty,
        'Found ${busesList.length} buses');

    final myBusResp = await req(method: 'GET', path: '/api/buses/my-assigned', token: driverToken);
    final assignedBus = myBusResp['body']?['bus'];
    reportResult('Driver assigned bus (/api/buses/my-assigned)',
        myBusResp['statusCode'] == 200 && assignedBus != null,
        'Bus: ${assignedBus?['bus_number']}');

    final busId = assignedBus?['id'] ?? (busesList.isNotEmpty ? busesList.first['id'] : 1);
    final busFuelType = assignedBus?['fuel_type'] ?? 'DIESEL';
    final busOdo = double.tryParse(assignedBus?['current_odometer']?.toString() ?? '1000') ?? 1000.0;

    // 5. Fuel Ticket Workflow
    print('\nTesting Fuel Ticket Workflow (Driver & VC):');
    final raiseTicketResp = await req(
      method: 'POST',
      path: '/api/tickets',
      token: driverToken,
      body: {
        'bus_id': busId,
        'fuel_type': busFuelType,
        'requested_litres': 45.0,
        'reason': 'Test scheduled trip for automated verification',
        'odometer_reading': busOdo + 10.0,
      },
    );
    final createdTicket = raiseTicketResp['body']?['ticket'];
    final ticketId = createdTicket?['id'];
    reportResult('Driver raises fuel ticket (status: PENDING)',
        raiseTicketResp['statusCode'] == 201 && ticketId != null && createdTicket?['status'] == 'PENDING',
        'Ticket ID: $ticketId, Status: ${raiseTicketResp['statusCode']}');

    // Verification: Admin attempting approval MUST receive 403 Forbidden
    if (ticketId != null) {
      final adminApproveResp = await req(
        method: 'POST',
        path: '/api/tickets/$ticketId/approve',
        token: adminToken,
      );
      reportResult('Strict Permission: Admin cannot approve fuel ticket (403 Forbidden)',
          adminApproveResp['statusCode'] == 403,
          'Received: ${adminApproveResp['statusCode']}');

      // VC approving ticket MUST succeed
      final vcApproveResp = await req(
        method: 'POST',
        path: '/api/tickets/$ticketId/approve',
        token: vcToken,
      );
      final approvedTicket = vcApproveResp['body']?['ticket'];
      reportResult('VC approves fuel ticket (status: APPROVED)',
          vcApproveResp['statusCode'] == 200 && approvedTicket?['status'] == 'APPROVED',
          'Status: ${approvedTicket?['status']}');
    } else {
      reportResult('Strict Permission: Admin cannot approve fuel ticket (403 Forbidden)', false, 'Ticket creation failed');
      reportResult('VC approves fuel ticket (status: APPROVED)', false, 'Ticket creation failed');
    }

    // Driver status check
    final driverStatusResp = await req(method: 'GET', path: '/api/tickets/driver-status', token: driverToken);
    reportResult('Driver ticket status shows can_submit_bill = true',
        driverStatusResp['statusCode'] == 200 && driverStatusResp['body']?['can_submit_bill'] == true,
        'can_submit_bill: ${driverStatusResp['body']?['can_submit_bill']}');

    // 6. Fuel Bill Submission Workflow
    print('\nTesting Fuel Bill Submission & Receipt Linking:');
    final submitBillResp = await req(
      method: 'POST',
      path: '/api/fuel/submit',
      token: driverToken,
      body: {
        'ticket_id': ticketId,
        'bus_id': busId,
        'fuel_litres': 45.0,
        'rate_per_litre': 92.50,
        'total_cost': 4162.50,
        'odometer_reading': busOdo + 20.0,
        'fuel_station_name': 'IOC DEALERS, DSS FUEL SOUK',
        'fuel_type': busFuelType,
        'bill_image_filename': 'receipt_demo_demo01.jpg',
      },
    );
    final createdBill = submitBillResp['body']?['fuel_record'];
    final billId = createdBill?['id'];
    reportResult('Driver submits fuel bill linked to approved ticket (status: PENDING)',
        submitBillResp['statusCode'] == 201 && billId != null && createdBill?['status'] == 'PENDING',
        'Bill ID: $billId, Code: ${createdBill?['reference_code']}');

    // Verify ticket transitioned to BILL_SUBMITTED
    final ticketAfterBill = await req(method: 'GET', path: '/api/tickets/$ticketId', token: driverToken);
    reportResult('Ticket status updated to BILL_SUBMITTED',
        ticketAfterBill['body']?['ticket']?['status'] == 'BILL_SUBMITTED',
        'Status: ${ticketAfterBill['body']?['ticket']?['status']}');

    // 7. Bill Approval Workflow (Admin / VC)
    print('\nTesting Bill Review & Approval:');
    final approveBillResp = await req(
      method: 'POST',
      path: '/api/approvals/$billId/approve',
      token: adminToken,
      body: {'remarks': 'Automated verification approval'},
    );
    final approvedBill = approveBillResp['body']?['fuel_record'];
    reportResult('Admin approves submitted fuel bill (status: APPROVED)',
        approveBillResp['statusCode'] == 200 && approvedBill?['status'] == 'APPROVED',
        'Status: ${approvedBill?['status']}');

    // 8. Secure Bill Receipt Viewing
    print('\nTesting Secure Bill Image Serving:');
    final billImageResp = await req(
      method: 'GET',
      path: '/api/bills/receipt_demo_demo01.jpg',
      token: adminToken,
    );
    reportResult('Authorized receipt retrieval (/api/bills/...)',
        billImageResp['statusCode'] == 200,
        'Status: ${billImageResp['statusCode']}');

    // 9. Analytics & Dashboard Metrics
    print('\nTesting Analytics & Reporting:');
    final overviewResp = await req(method: 'GET', path: '/api/analytics/overview', token: adminToken);
    reportResult('Analytics overview metrics (/api/analytics/overview)',
        overviewResp['statusCode'] == 200 && overviewResp['body'].containsKey('total_spend'),
        'Total Spend: ${overviewResp['body']?['total_spend']}');

    final trendsResp = await req(method: 'GET', path: '/api/analytics/monthly-trends', token: adminToken);
    reportResult('Monthly trends analytics (/api/analytics/monthly-trends)',
        trendsResp['statusCode'] == 200 && trendsResp['body'].containsKey('monthly_trends'),
        'Months: ${(trendsResp['body']?['monthly_trends'] as List?)?.length}');

    final effResp = await req(method: 'GET', path: '/api/analytics/bus-efficiency', token: adminToken);
    reportResult('Bus efficiency analytics (/api/analytics/bus-efficiency)',
        effResp['statusCode'] == 200 && effResp['body'].containsKey('bus_efficiency'),
        'Buses: ${(effResp['body']?['bus_efficiency'] as List?)?.length}');

    // 10. PDF Report Generation
    print('\nTesting PDF Report Generation:');
    final weeklyPdf = await req(method: 'GET', path: '/api/reports/fuel-pdf', token: adminToken, queryParams: {'period': 'weekly'});
    reportResult('Weekly PDF Report generation (/api/reports/fuel-pdf?period=weekly)',
        weeklyPdf['statusCode'] == 200 && (weeklyPdf['headers'] as HttpHeaders).contentType?.mimeType == 'application/pdf',
        'Content-Type: ${(weeklyPdf['headers'] as HttpHeaders).contentType}');

    final monthlyPdf = await req(method: 'GET', path: '/api/reports/fuel-pdf', token: adminToken, queryParams: {'period': 'monthly'});
    reportResult('Monthly PDF Report generation (/api/reports/fuel-pdf?period=monthly)',
        monthlyPdf['statusCode'] == 200 && (monthlyPdf['headers'] as HttpHeaders).contentType?.mimeType == 'application/pdf',
        'Content-Type: ${(monthlyPdf['headers'] as HttpHeaders).contentType}');

    final yearlyPdf = await req(method: 'GET', path: '/api/reports/fuel-pdf', token: adminToken, queryParams: {'period': 'yearly'});
    reportResult('Yearly PDF Report generation (/api/reports/fuel-pdf?period=yearly)',
        yearlyPdf['statusCode'] == 200 && (yearlyPdf['headers'] as HttpHeaders).contentType?.mimeType == 'application/pdf',
        'Content-Type: ${(yearlyPdf['headers'] as HttpHeaders).contentType}');

    // 11. Audit Logs
    print('\nTesting Audit Trail:');
    final auditResp = await req(method: 'GET', path: '/api/audit-logs', token: adminToken);
    final auditLogs = (auditResp['body']?['audit_logs'] as List?) ?? [];
    reportResult('Audit logs retrieval (/api/audit-logs)',
        auditResp['statusCode'] == 200 && auditLogs.isNotEmpty,
        'Found ${auditLogs.length} audit entries');

    // 12. Indian Standard Time (IST) Verification
    print('\nTesting Bengaluru / IST Date & Time:');
    final sampleAudit = auditLogs.isNotEmpty ? auditLogs.first : null;
    final istDatetime = sampleAudit?['created_at_ist']?.toString() ?? '';
    final hasIstFormat = RegExp(r'\d{2}-\d{2}-\d{4} \d{2}:\d{2}:\d{2}').hasMatch(istDatetime);
    reportResult('Timestamps correctly formatted in IST (DD-MM-YYYY HH:mm:ss)',
        hasIstFormat,
        'Sample IST: $istDatetime');

  } catch (e, stack) {
    print('Unexpected error during test execution: $e');
    print(stack);
    failed++;
  } finally {
    client.close();
  }

  print('\n====================================================');
  print('TEST SUMMARY: $passed PASSED, $failed FAILED (TOTAL: ${passed + failed})');
  print('====================================================');
  if (failed > 0) {
    exit(1);
  }
}
