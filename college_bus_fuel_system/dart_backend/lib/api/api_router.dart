import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../db.dart';
import '../utils/response_utils.dart';
import 'analytics_routes.dart';
import 'approval_routes.dart';
import 'audit_routes.dart';
import 'auth_routes.dart';
import 'bill_routes.dart';
import 'bunk_routes.dart';
import 'bus_routes.dart';
import 'driver_routes.dart';
import 'fuel_routes.dart';
import 'report_routes.dart';
import 'schedule_routes.dart';
import 'student_routes.dart';
import 'ticket_routes.dart';
import 'user_routes.dart';

/// Unified API router keeping all /api/* endpoint groups inside dart_backend/lib/api/.
Router createApiRouter() {
  final app = Router();

  // Health check endpoint
  app.get('/api/health', (Request request) async {
    final adminRow = await DB.queryOne("SELECT COUNT(*) as cnt FROM users WHERE role = 'ADMIN' AND is_active = 1");
    final adminCount = int.tryParse(adminRow?['cnt']?.toString() ?? '0') ?? 0;
    return jsonResponse({
      'status': 'healthy',
      'service': 'College Bus Fuel Management System API (Dart Shelf)',
      'engine': 'Dart 3.13.5 (Shelf)',
      'needs_initial_setup': adminCount == 0,
    });
  });

  // Mount API Blueprints
  app.mount('/api/auth', authRoutes());
  app.mount('/api/tickets', ticketRoutes());
  app.mount('/api/bunk', bunkRoutes());
  app.mount('/api/fuel', fuelRoutes());
  app.mount('/api/approvals', approvalRoutes());
  app.mount('/api/buses', busRoutes());
  app.mount('/api/drivers', driverRoutes());
  app.mount('/api/users', userRoutes());
  app.mount('/api/bills', billRoutes());
  app.mount('/api/analytics', analyticsRoutes());
  app.mount('/api/reports', reportRoutes());
  app.mount('/api/audit-logs', auditRoutes());
  app.mount('/api/student', studentRoutes());
  app.mount('/api/schedules', scheduleRoutes());

  return app;
}
