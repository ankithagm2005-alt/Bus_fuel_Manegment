import 'dart:convert';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../constants/bus_routes.dart';
import '../db.dart';
import '../middleware/auth_middleware.dart';
import '../utils/date_utils.dart';
import '../utils/response_utils.dart';

const _auditBaseQuery = '''
SELECT a.*, u.full_name as actor_name
FROM audit_logs a
LEFT JOIN users u ON a.actor_id = u.id
''';

Router auditRoutes() {
  final router = Router();

  // GET /api/audit-logs
  router.get('/', (Request request) async {
    final authErr = checkRole(request, ['ADMIN']);
    if (authErr != null) return authErr;

    String where = '1=1';
    final params = <String, dynamic>{};

    final action = request.url.queryParameters['action'];
    if (action != null && action.isNotEmpty) {
      where += ' AND a.action = :act';
      params['act'] = action;
    }

    final entityType = request.url.queryParameters['entity_type'];
    if (entityType != null && entityType.isNotEmpty) {
      where += ' AND a.entity_type = :et';
      params['et'] = entityType.toUpperCase();
    }

    final rows = await DB.queryRows(
      '$_auditBaseQuery WHERE $where ORDER BY a.created_at DESC, a.id DESC LIMIT 250',
      params,
    );

    final logs = rows.map((r) {
      dynamic prev;
      dynamic next;
      try {
        if (r['previous_state'] != null) prev = jsonDecode(r['previous_state'].toString());
      } catch (_) {
        prev = r['previous_state'];
      }
      try {
        if (r['new_state'] != null) next = jsonDecode(r['new_state'].toString());
      } catch (_) {
        next = r['new_state'];
      }

      final createdAt = r['created_at'];
      final rawRoute = r['bus_route']?.toString();
      final routeName = BusRouteCatalog.normalizeRoute(rawRoute) ?? (rawRoute?.trim().isNotEmpty == true ? rawRoute!.trim() : null);

      return {
        'id': int.parse(r['id'].toString()),
        'actor_id': r['actor_id'] != null ? int.tryParse(r['actor_id'].toString()) : null,
        'actor_name': r['actor_name']?.toString() ?? 'System/Initial Setup',
        'actor_role': r['actor_role']?.toString() ?? 'SYSTEM',
        'action': r['action']?.toString() ?? '',
        'entity_type': r['entity_type']?.toString() ?? '',
        'entity_id': int.tryParse(r['entity_id']?.toString() ?? '0') ?? 0,
        'module_name': r['module_name']?.toString() ?? 'System',
        'bus_route': routeName,
        'bus_route_stops': BusRouteCatalog.stopsFor(routeName),
        'previous_state': prev,
        'new_state': next,
        'details': r['details']?.toString() ?? '',
        'created_at': IstDateUtils.formatIsoUtc(createdAt),
        'created_at_ist': IstDateUtils.formatIstDateTime(createdAt),
        'formatted_date': IstDateUtils.formatIstDate(createdAt),
        'formatted_time': IstDateUtils.formatIstTime(createdAt),
        'formatted_datetime': IstDateUtils.formatIstDateTime(createdAt),
      };
    }).toList();

    return jsonResponse({'audit_logs': logs});
  });

  return router;
}
