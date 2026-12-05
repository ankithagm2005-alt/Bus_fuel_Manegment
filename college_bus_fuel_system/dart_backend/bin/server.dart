import 'dart:io';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_cors_headers/shelf_cors_headers.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf_static/shelf_static.dart';
import '../lib/config.dart';
import '../lib/db.dart';
import '../lib/middleware/auth_middleware.dart';
import '../lib/routes/analytics_routes.dart';
import '../lib/routes/approval_routes.dart';
import '../lib/routes/audit_routes.dart';
import '../lib/routes/auth_routes.dart';
import '../lib/routes/bill_routes.dart';
import '../lib/routes/bunk_routes.dart';
import '../lib/routes/bus_routes.dart';
import '../lib/routes/driver_routes.dart';
import '../lib/routes/fuel_routes.dart';
import '../lib/routes/report_routes.dart';
import '../lib/routes/schedule_routes.dart';
import '../lib/routes/student_routes.dart';
import '../lib/routes/ticket_routes.dart';
import '../lib/routes/user_routes.dart';
import '../lib/services/student_schema_service.dart';
import '../lib/utils/response_utils.dart';

void main(List<String> args) async {
  // 1. Load configuration
  AppConfig.load();

  // 2. Initialize Database pool & Student/Schedule schema
  await DB.init();
  await StudentSchemaService.ensureInitialized();

  // 3. Assemble API router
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

  // Static serving for Flutter Web Frontend & Driver App
  final baseDir = Directory.current.path;
  final frontendDist = Directory('$baseDir/../flutter_web/build/web');
  final driverAppDist = Directory('$baseDir/../driver_app/build/web');

  // Unified Handler Pipeline
  final pipeline = const Pipeline()
      .addMiddleware(logRequests())
      .addMiddleware(corsHeaders(
        headers: {
          ACCESS_CONTROL_ALLOW_ORIGIN: '*',
          ACCESS_CONTROL_ALLOW_METHODS: 'GET, POST, PUT, DELETE, OPTIONS',
          ACCESS_CONTROL_ALLOW_HEADERS: 'Origin, Content-Type, Authorization, Accept, X-Requested-With',
        },
      ))
      .addMiddleware(authExtractor())
      .addHandler((Request request) async {
        // First try API router
        final response = await app(request);
        if (response.statusCode != 404 || request.url.path.startsWith('api/')) {
          return response;
        }

        // Driver web app static route
        if (request.url.path == 'driver' || request.url.path.startsWith('driver/')) {
          if (driverAppDist.existsSync()) {
            final staticDriverHandler = createStaticHandler(
              driverAppDist.path,
              defaultDocument: 'index.html',
            );
            return await staticDriverHandler(request.change(path: 'driver'));
          }
          return Response.notFound('Driver App build not found.');
        }

        // Flutter Web frontend static route / SPA fallback
        if (frontendDist.existsSync()) {
          final staticFrontendHandler = createStaticHandler(
            frontendDist.path,
            defaultDocument: 'index.html',
          );
          final res = await staticFrontendHandler(request);
          if (res.statusCode != 404) return res;

          // SPA Fallback: serve index.html for non-asset routes
          final indexFile = File('${frontendDist.path}/index.html');
          if (indexFile.existsSync()) {
            return Response.ok(
              indexFile.openRead(),
              headers: {'content-type': 'text/html; charset=utf-8'},
            );
          }
        }

        return response;
      });

  // Override port if passed as CLI argument or environment variable
  int serverPort = AppConfig.port;
  if (args.isNotEmpty) {
    serverPort = int.tryParse(args[0]) ?? serverPort;
  }

  final server = await io.serve(pipeline, InternetAddress.anyIPv4, serverPort);
  HttpServer? ipv6Server;
  try {
    ipv6Server = await io.serve(pipeline, InternetAddress.loopbackIPv6, serverPort);
  } catch (_) {}
  print('[Dart Server] College Bus Fuel Management System REST API running on http://127.0.0.1:${server.port}');

  // Graceful shutdown
  ProcessSignal.sigint.watch().listen((_) async {
    print('[Dart Server] Shutting down...');
    await server.close(force: true);
    await ipv6Server?.close(force: true);
    await DB.close();
    exit(0);
  });
}
