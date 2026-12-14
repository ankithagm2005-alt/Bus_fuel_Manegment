/// Backend REST API route prefixes & endpoints exposed by dart_backend/lib/api/.
class ApiEndpoints {
  static const String health = '/health';
  static const String authLogin = '/auth/login';
  static const String authMe = '/auth/me';
  static const String authSetupStatus = '/auth/setup-status';
  static const String studentLogin = '/student/login';
  static const String tickets = '/tickets';
  static const String bunkVerifyTicket = '/bunk/verify-ticket';
  static const String bunkScannedBills = '/bunk/scanned-bills';
  static const String bunkAnalytics = '/bunk/analytics';
  static const String bunkReportsPdf = '/bunk/reports/pdf';
  static const String buses = '/buses';
  static const String drivers = '/drivers';
  static const String users = '/users';
  static const String analytics = '/analytics';
  static const String reports = '/reports';
  static const String auditLogs = '/audit-logs';
  static const String student = '/student';
  static const String schedules = '/schedules';
}
