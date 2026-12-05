import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../db.dart';
import '../middleware/auth_middleware.dart';
import '../models/fuel_record_model.dart';
import '../utils/response_utils.dart';

const _fuelBaseQuery = '''
SELECT r.*,
       u.full_name as driver_name,
       b.bus_number, b.registration_number, b.fuel_type as bus_fuel_type,
       t.ticket_number,
       rev.full_name as reviewer_name
FROM fuel_records r
LEFT JOIN users u ON r.driver_id = u.id
LEFT JOIN buses b ON r.bus_id = b.id
LEFT JOIN fuel_tickets t ON r.ticket_id = t.id
LEFT JOIN users rev ON r.reviewed_by = rev.id
''';

Router driverRoutes() {
  final router = Router();

  // GET /api/drivers
  router.get('/', (Request request) async {
    final authErr = checkRole(request, ['ADMIN']);
    if (authErr != null) return authErr;

    final drivers = await DB.queryRows("SELECT * FROM users WHERE role = 'DRIVER' ORDER BY full_name ASC");
    final results = <Map<String, dynamic>>[];

    for (final d in drivers) {
      final did = int.parse(d['id'].toString());
      final bus = await DB.queryOne('SELECT * FROM buses WHERE assigned_driver_id = :did', {'did': did});

      final totalRecordsRow = await DB.queryOne('SELECT COUNT(*) as cnt FROM fuel_records WHERE driver_id = :did', {'did': did});
      final pendingRow = await DB.queryOne("SELECT COUNT(*) as cnt FROM fuel_records WHERE driver_id = :did AND status = 'PENDING'", {'did': did});
      final approvedRow = await DB.queryOne("SELECT COUNT(*) as cnt, COALESCE(SUM(total_cost), 0) as spend FROM fuel_records WHERE driver_id = :did AND status = 'APPROVED'", {'did': did});

      results.add({
        'id': did,
        'username': d['username'],
        'full_name': d['full_name'],
        'email': d['email'],
        'phone_number': d['phone_number'],
        'is_active': d['is_active'] == 1 || d['is_active'] == true,
        'assigned_bus_id': bus != null ? int.tryParse(bus['id'].toString()) : null,
        'assigned_bus_number': bus?['bus_number'],
        'assigned_bus_registration': bus?['registration_number'],
        'assigned_bus_fuel_type': bus?['fuel_type'],
        'total_records': int.tryParse(totalRecordsRow?['cnt']?.toString() ?? '0') ?? 0,
        'pending_count': int.tryParse(pendingRow?['cnt']?.toString() ?? '0') ?? 0,
        'approved_count': int.tryParse(approvedRow?['cnt']?.toString() ?? '0') ?? 0,
        'approved_spend': double.tryParse(approvedRow?['spend']?.toString() ?? '0.0') ?? 0.0,
      });
    }

    return jsonResponse({'drivers': results});
  });

  // GET /api/drivers/<id>/records
  router.get('/<id|[0-9]+>/records', (Request request, String id) async {
    final authErr = checkRole(request, ['ADMIN', 'DRIVER']);
    if (authErr != null) return authErr;
    final user = getCurrentUser(request)!;

    final driverId = int.tryParse(id) ?? 0;
    if (user.role == 'DRIVER' && user.id != driverId) {
      return errorResponse('Forbidden: You cannot view records of other drivers.', statusCode: 403);
    }

    final driver = await DB.queryOne("SELECT * FROM users WHERE id = :id AND role = 'DRIVER'", {'id': driverId});
    if (driver == null) {
      return errorResponse('User ID $id is not a driver.', statusCode: 400);
    }

    final bus = await DB.queryOne('SELECT * FROM buses WHERE assigned_driver_id = :did', {'did': driverId});

    String where = 'r.driver_id = :did';
    final params = <String, dynamic>{'did': driverId};

    final st = request.url.queryParameters['status'];
    if (st != null && st.isNotEmpty) {
      where += ' AND r.status = :st';
      params['st'] = st.toUpperCase();
    }

    final bid = request.url.queryParameters['bus_id'];
    if (bid != null && bid.isNotEmpty) {
      where += ' AND r.bus_id = :bid';
      params['bid'] = int.tryParse(bid) ?? 0;
    }

    final rows = await DB.queryRows('$_fuelBaseQuery WHERE $where ORDER BY r.bill_date DESC, r.created_at DESC', params);
    final records = rows.map((r) => FuelRecordModel.fromMap(r).toDict()).toList();

    return jsonResponse({
      'driver': {
        'id': driverId,
        'username': driver['username'],
        'full_name': driver['full_name'],
        'email': driver['email'],
        'phone_number': driver['phone_number'],
        'assigned_bus_number': bus?['bus_number'],
        'assigned_bus_fuel_type': bus?['fuel_type'],
      },
      'records': records,
    });
  });

  return router;
}
