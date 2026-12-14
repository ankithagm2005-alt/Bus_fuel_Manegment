import 'dart:convert';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../db.dart';
import '../middleware/auth_middleware.dart';
import '../models/fuel_record_model.dart';
import '../services/mileage_service.dart';
import '../utils/auth_helpers.dart';
import '../utils/date_utils.dart';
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

Router approvalRoutes() {
  final router = Router();

  // POST /api/approvals/<id>/approve
  router.post('/<id|[0-9]+>/approve', (Request request, String id) async {
    final authErr = checkRole(request, ['ADMIN']);
    if (authErr != null) return authErr;
    final actor = getCurrentUser(request)!;

    final recordId = int.tryParse(id) ?? 0;
    final row = await DB.queryOne('$_fuelBaseQuery WHERE r.id = :id', {'id': recordId});
    if (row == null) {
      return errorResponse('Fuel record not found.', statusCode: 404);
    }

    final record = FuelRecordModel.fromMap(row);
    if (record.status == 'APPROVED') {
      return errorResponse('Record has already been approved.', statusCode: 400);
    }

    final body = await request.readAsString();
    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {}

    final remarks = data['remarks']?.toString().trim() ?? '';
    final now = IstDateUtils.nowUtc();
    final nowStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

    await DB.execute(
      "UPDATE fuel_records SET "
      "status = 'APPROVED', reviewed_by = :uid, reviewed_at = :ra, updated_at = :ua, "
      "admin_remarks = :rem "
      "WHERE id = :id",
      {
        'uid': actor.id,
        'ra': nowStr,
        'ua': nowStr,
        'rem': remarks,
        'id': recordId,
      },
    );

    // Update bus current odometer if greater
    final busRow = await DB.queryOne('SELECT current_odometer FROM buses WHERE id = :bid', {'bid': record.busId});
    if (busRow != null) {
      final busOdo = double.tryParse(busRow['current_odometer']?.toString() ?? '0') ?? 0.0;
      if (record.odometerReading > busOdo) {
        await DB.execute(
          'UPDATE buses SET current_odometer = :odo, updated_at = :ua WHERE id = :bid',
          {'odo': record.odometerReading, 'ua': nowStr, 'bid': record.busId},
        );
      }
    }

    await MileageService.calculateRecordMileage(recordId);

    final updatedRow = await DB.queryOne('$_fuelBaseQuery WHERE r.id = :id', {'id': recordId});
    final updatedModel = FuelRecordModel.fromMap(updatedRow!);

    await AuthHelpers.logAuditAction(
      userId: actor.id,
      action: 'RECORD_APPROVED',
      entityType: 'FUEL_RECORD',
      entityId: recordId,
      details: 'Fuel record ${record.referenceCode} approved by ${actor.role} ${actor.fullName}. Remarks: $remarks',
    );

    return jsonResponse({
      'message': 'Fuel record ${record.referenceCode} approved successfully.',
      'fuel_record': updatedModel.toDict(),
    });
  });

  // POST /api/approvals/<id>/reject
  router.post('/<id|[0-9]+>/reject', (Request request, String id) async {
    final authErr = checkRole(request, ['ADMIN']);
    if (authErr != null) return authErr;
    final actor = getCurrentUser(request)!;

    final recordId = int.tryParse(id) ?? 0;
    final row = await DB.queryOne('$_fuelBaseQuery WHERE r.id = :id', {'id': recordId});
    if (row == null) {
      return errorResponse('Fuel record not found.', statusCode: 404);
    }

    final record = FuelRecordModel.fromMap(row);
    final body = await request.readAsString();
    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {}

    final rejectionReason = data['rejection_reason']?.toString().trim() ?? '';
    if (rejectionReason.isEmpty) {
      return errorResponse('A rejection reason is required.', statusCode: 400);
    }

    final now = IstDateUtils.nowUtc();
    final nowStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

    await DB.execute(
      "UPDATE fuel_records SET "
      "status = 'REJECTED', reviewed_by = :uid, reviewed_at = :ra, updated_at = :ua, "
      "admin_remarks = :rem "
      "WHERE id = :id",
      {
        'uid': actor.id,
        'ra': nowStr,
        'ua': nowStr,
        'rem': rejectionReason,
        'id': recordId,
      },
    );

    final updatedRow = await DB.queryOne('$_fuelBaseQuery WHERE r.id = :id', {'id': recordId});
    final updatedModel = FuelRecordModel.fromMap(updatedRow!);

    await AuthHelpers.logAuditAction(
      userId: actor.id,
      action: 'RECORD_REJECTED',
      entityType: 'FUEL_RECORD',
      entityId: recordId,
      details: 'Fuel record ${record.referenceCode} rejected by Administrator ${actor.fullName}. Reason: $rejectionReason',
    );

    return jsonResponse({
      'message': 'Fuel record ${record.referenceCode} rejected.',
      'fuel_record': updatedModel.toDict(),
    });
  });

  // POST /api/approvals/<id>/request-correction
  router.post('/<id|[0-9]+>/request-correction', (Request request, String id) async {
    final authErr = checkRole(request, ['ADMIN']);
    if (authErr != null) return authErr;
    final actor = getCurrentUser(request)!;

    final recordId = int.tryParse(id) ?? 0;
    final row = await DB.queryOne('$_fuelBaseQuery WHERE r.id = :id', {'id': recordId});
    if (row == null) {
      return errorResponse('Fuel record not found.', statusCode: 404);
    }

    final record = FuelRecordModel.fromMap(row);
    final body = await request.readAsString();
    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {}

    final correctionNotes = data['correction_notes']?.toString().trim() ?? '';
    if (correctionNotes.isEmpty) {
      return errorResponse('Correction notes explaining what the driver needs to fix are required.', statusCode: 400);
    }

    final now = IstDateUtils.nowUtc();
    final nowStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

    await DB.execute(
      "UPDATE fuel_records SET "
      "status = 'CORRECTION_REQUIRED', correction_notes = :cn, reviewed_by = :uid, reviewed_at = :ra, updated_at = :ua "
      "WHERE id = :id",
      {
        'cn': correctionNotes,
        'uid': actor.id,
        'ra': nowStr,
        'ua': nowStr,
        'id': recordId,
      },
    );

    final updatedRow = await DB.queryOne('$_fuelBaseQuery WHERE r.id = :id', {'id': recordId});
    final updatedModel = FuelRecordModel.fromMap(updatedRow!);

    await AuthHelpers.logAuditAction(
      userId: actor.id,
      action: 'RECORD_CORRECTION_REQUESTED',
      entityType: 'FUEL_RECORD',
      entityId: recordId,
      details: 'Correction requested for ${record.referenceCode} by ${actor.role} ${actor.fullName}. Instructions: $correctionNotes',
    );

    return jsonResponse({
      'message': 'Correction requested for ${record.referenceCode}. Driver notified for resubmission.',
      'fuel_record': updatedModel.toDict(),
    });
  });

  return router;
}
