import 'dart:convert';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../constants/bus_routes.dart';
import '../db.dart';
import '../middleware/auth_middleware.dart';
import '../models/bus_model.dart';
import '../utils/auth_helpers.dart';
import '../utils/date_utils.dart';
import '../utils/response_utils.dart';

const _busBaseQuery = '''
SELECT b.*, u.full_name as assigned_driver_name
FROM buses b
LEFT JOIN users u ON b.assigned_driver_id = u.id
''';

Router busRoutes() {
  final router = Router();

  // GET /api/buses
  router.get('/', (Request request) async {
    final rows = await DB.queryRows('$_busBaseQuery ORDER BY b.bus_number ASC');
    final buses = rows.map((r) => BusModel.fromMap(r).toDict()).toList();
    return jsonResponse({'buses': buses});
  });

  // GET /api/buses/my-assigned
  router.get('/my-assigned', (Request request) async {
    final authErr = checkRole(request, ['DRIVER']);
    if (authErr != null) return authErr;
    final driver = getCurrentUser(request)!;

    final row = await DB.queryOne("$_busBaseQuery WHERE b.assigned_driver_id = :did AND b.status = 'ACTIVE'", {'did': driver.id});
    if (row == null) {
      return jsonResponse({'bus': null, 'message': 'No active bus currently assigned to your profile.'});
    }

    final bus = BusModel.fromMap(row);
    return jsonResponse({'bus': bus.toDict()});
  });

  // GET /api/buses/<id>
  router.get('/<id|[0-9]+>', (Request request, String id) async {
    final row = await DB.queryOne('$_busBaseQuery WHERE b.id = :id', {'id': int.tryParse(id) ?? 0});
    if (row == null) {
      return errorResponse('Bus not found', statusCode: 404);
    }
    return jsonResponse({'bus': BusModel.fromMap(row).toDict()});
  });

  // POST /api/buses
  router.post('/', (Request request) async {
    final authErr = checkRole(request, ['ADMIN']);
    if (authErr != null) return authErr;
    final admin = getCurrentUser(request)!;

    final body = await request.readAsString();
    final data = jsonDecode(body) as Map<String, dynamic>;

    final busNumber = data['bus_number']?.toString().trim() ?? '';
    final regNumber = data['registration_number']?.toString().trim().toUpperCase() ?? '';
    final modelName = data['model_name']?.toString().trim() ?? '';
    final tankCapacity = double.tryParse(data['fuel_tank_capacity']?.toString() ?? '150.0') ?? 150.0;
    final fuelType = (data['fuel_type']?.toString() ?? 'DIESEL').trim().toUpperCase();
    final currentOdometer = double.tryParse(data['current_odometer']?.toString() ?? '0.0') ?? 0.0;
    final assignedDriverId = data['assigned_driver_id'] != null ? int.tryParse(data['assigned_driver_id'].toString()) : null;
    final rawRoute = data['bus_route']?.toString().trim();
    final normalizedRoute = BusRouteCatalog.normalizeRoute(rawRoute);

    if (busNumber.isEmpty || regNumber.isEmpty) {
      return errorResponse('bus_number and registration_number are required.');
    }
    if (rawRoute != null && rawRoute.isNotEmpty && normalizedRoute == null) {
      return errorResponse('Invalid bus_route. Must select GMIT – Alur Route or GMIT – Budihal Route.');
    }

    final existingNum = await DB.queryOne('SELECT id FROM buses WHERE bus_number = :bn', {'bn': busNumber});
    if (existingNum != null) {
      return errorResponse('Bus number $busNumber already exists.');
    }

    final existingReg = await DB.queryOne('SELECT id FROM buses WHERE registration_number = :rn', {'rn': regNumber});
    if (existingReg != null) {
      return errorResponse('Registration number $regNumber already exists.');
    }

    final now = IstDateUtils.nowUtc();
    final nowStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

    await DB.execute(
      'INSERT INTO buses (bus_number, registration_number, model_name, fuel_tank_capacity, fuel_type, current_odometer, status, assigned_driver_id, bus_route, created_at, updated_at) '
      'VALUES (:bn, :rn, :mn, :ftc, :ft, :odo, :st, :did, :br, :ca, :ua)',
      {
        'bn': busNumber,
        'rn': regNumber,
        'mn': modelName,
        'ftc': tankCapacity,
        'ft': fuelType,
        'odo': currentOdometer,
        'st': (data['status']?.toString().trim().toUpperCase() ?? 'ACTIVE'),
        'did': assignedDriverId,
        'br': normalizedRoute,
        'ca': nowStr,
        'ua': nowStr,
      },
    );

    final inserted = await DB.queryOne('$_busBaseQuery WHERE b.bus_number = :bn', {'bn': busNumber});
    final busModel = BusModel.fromMap(inserted!);

    await AuthHelpers.logAuditAction(
      userId: admin.id,
      userRole: admin.role,
      action: 'BUS_CREATED',
      entityType: 'BUS',
      entityId: busModel.id,
      moduleName: 'Fleet Management',
      busRoute: busModel.busRoute,
      previousState: null,
      newState: {
        'bus_number': busModel.busNumber,
        'registration_number': busModel.registrationNumber,
        'bus_route': busModel.busRoute,
        'status': busModel.status,
      },
      details: 'Created college bus $busNumber ($regNumber)${busModel.busRoute != null ? ' • Route: ${busModel.busRoute}' : ''}',
    );

    return jsonResponse({
      'message': 'Bus registered successfully.',
      'bus': busModel.toDict(),
    }, statusCode: 201);
  });

  // PUT /api/buses/<id>
  router.put('/<id|[0-9]+>', (Request request, String id) async {
    final authErr = checkRole(request, ['ADMIN']);
    if (authErr != null) return authErr;
    final admin = getCurrentUser(request)!;

    final busId = int.tryParse(id) ?? 0;
    final row = await DB.queryOne('$_busBaseQuery WHERE b.id = :id', {'id': busId});
    if (row == null) {
      return errorResponse('Bus not found', statusCode: 404);
    }
    final oldBus = BusModel.fromMap(row);

    final body = await request.readAsString();
    final data = jsonDecode(body) as Map<String, dynamic>;

    final updates = <String, dynamic>{};
    if (data.containsKey('bus_number')) updates['bus_number'] = data['bus_number']?.toString().trim();
    if (data.containsKey('registration_number')) updates['registration_number'] = data['registration_number']?.toString().trim().toUpperCase();
    if (data.containsKey('model_name')) updates['model_name'] = data['model_name']?.toString().trim();
    if (data.containsKey('fuel_tank_capacity')) updates['fuel_tank_capacity'] = double.tryParse(data['fuel_tank_capacity'].toString());
    if (data.containsKey('fuel_type')) updates['fuel_type'] = data['fuel_type']?.toString().trim().toUpperCase();
    if (data.containsKey('current_odometer')) updates['current_odometer'] = double.tryParse(data['current_odometer'].toString());
    if (data.containsKey('status')) updates['status'] = data['status']?.toString().trim().toUpperCase();
    if (data.containsKey('assigned_driver_id')) {
      final val = data['assigned_driver_id'];
      updates['assigned_driver_id'] = (val != null && val.toString().isNotEmpty) ? int.tryParse(val.toString()) : null;
    }
    if (data.containsKey('bus_route')) {
      final rawRoute = data['bus_route']?.toString().trim();
      final normRoute = BusRouteCatalog.normalizeRoute(rawRoute);
      if (rawRoute != null && rawRoute.isNotEmpty && normRoute == null) {
        return errorResponse('Invalid bus_route. Must select GMIT – Alur Route or GMIT – Budihal Route.');
      }
      updates['bus_route'] = normRoute;
    }

    final now = IstDateUtils.nowUtc();
    final nowStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

    final setSql = StringBuffer();
    final params = <String, dynamic>{'id': busId, 'ua': nowStr};
    updates.forEach((k, v) {
      setSql.write('$k = :$k, ');
      params[k] = v;
    });
    setSql.write('updated_at = :ua');

    await DB.execute('UPDATE buses SET $setSql WHERE id = :id', params);

    final updatedRow = await DB.queryOne('$_busBaseQuery WHERE b.id = :id', {'id': busId});
    final updatedBus = BusModel.fromMap(updatedRow!);

    final routeChanged = oldBus.busRoute != updatedBus.busRoute;
    await AuthHelpers.logAuditAction(
      userId: admin.id,
      userRole: admin.role,
      action: routeChanged ? 'BUS_ROUTE_CHANGED' : 'BUS_UPDATED',
      entityType: 'BUS',
      entityId: busId,
      moduleName: 'Fleet Management',
      busRoute: updatedBus.busRoute ?? oldBus.busRoute,
      previousState: {
        'bus_number': oldBus.busNumber,
        'bus_route': oldBus.busRoute,
        'assigned_driver_id': oldBus.assignedDriverId,
        'status': oldBus.status,
      },
      newState: {
        'bus_number': updatedBus.busNumber,
        'bus_route': updatedBus.busRoute,
        'assigned_driver_id': updatedBus.assignedDriverId,
        'status': updatedBus.status,
      },
      details: routeChanged
          ? "Updated bus ${updatedBus.busNumber} route from '${oldBus.busRoute ?? 'Unassigned'}' to '${updatedBus.busRoute ?? 'Unassigned'}'"
          : 'Updated details for bus ${updatedBus.busNumber}',
    );

    return jsonResponse({
      'message': 'Bus details updated successfully.',
      'bus': updatedBus.toDict(),
    });
  });

  // DELETE /api/buses/<id>
  router.delete('/<id|[0-9]+>', (Request request, String id) async {
    final authErr = checkRole(request, ['ADMIN']);
    if (authErr != null) return authErr;
    final admin = getCurrentUser(request)!;

    final busId = int.tryParse(id) ?? 0;
    final row = await DB.queryOne('$_busBaseQuery WHERE b.id = :id', {'id': busId});
    if (row == null) {
      return errorResponse('Bus not found', statusCode: 404);
    }
    final oldBus = BusModel.fromMap(row);

    final ticketRef = await DB.queryOne('SELECT COUNT(*) as cnt FROM fuel_tickets WHERE bus_id = :id', {'id': busId});
    final ticketCnt = int.tryParse(ticketRef?['cnt']?.toString() ?? '0') ?? 0;
    final recRef = await DB.queryOne('SELECT COUNT(*) as cnt FROM fuel_records WHERE bus_id = :id', {'id': busId});
    final recCnt = int.tryParse(recRef?['cnt']?.toString() ?? '0') ?? 0;

    if (ticketCnt > 0 || recCnt > 0) {
      return errorResponse(
        'Cannot delete bus ${oldBus.busNumber} because it has existing fuel tickets or records. Set its status to INACTIVE instead.',
        statusCode: 409,
      );
    }

    await DB.execute('DELETE FROM buses WHERE id = :id', {'id': busId});

    await AuthHelpers.logAuditAction(
      userId: admin.id,
      userRole: admin.role,
      action: 'BUS_DELETED',
      entityType: 'BUS',
      entityId: busId,
      moduleName: 'Fleet Management',
      busRoute: oldBus.busRoute,
      previousState: {
        'bus_number': oldBus.busNumber,
        'registration_number': oldBus.registrationNumber,
        'bus_route': oldBus.busRoute,
      },
      newState: null,
      details: 'Deleted college bus ${oldBus.busNumber} (${oldBus.registrationNumber})',
    );

    return jsonResponse({'message': 'Bus ${oldBus.busNumber} deleted successfully.'});
  });

  return router;
}
