import 'dart:io';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../config.dart';
import '../db.dart';
import '../middleware/auth_middleware.dart';
import '../utils/response_utils.dart';

Router billRoutes() {
  final router = Router();

  // GET /api/bills/<filename>
  router.get('/<filename>', (Request request, String filename) async {
    // 1. Sanitize filename
    final cleanName = p.basename(filename);
    if (cleanName.contains('..') || cleanName.contains('/') || cleanName.contains(r'\')) {
      return errorResponse('Invalid file path requested', statusCode: 400);
    }

    // 2. Extract and verify user (Admin or owning Driver only)
    final authErr = checkRole(request, ['ADMIN', 'DRIVER']);
    if (authErr != null) return authErr;
    final user = getCurrentUser(request)!;

    // 3. Driver permission check
    if (user.role == 'DRIVER') {
      final rec = await DB.queryOne(
        'SELECT id FROM fuel_records WHERE bill_image_filename = :fn AND driver_id = :did',
        {'fn': cleanName, 'did': user.id},
      );
      if (rec == null) {
        return errorResponse('Forbidden: You do not have permission to view this receipt.', statusCode: 403);
      }
    }

    // 4. Locate file on disk
    final targetFile = File('${AppConfig.uploadFolder}/$cleanName');

    if (!targetFile.existsSync()) {
      return errorResponse('Receipt image file not found on server.', statusCode: 404);
    }

    final mimeType = lookupMimeType(targetFile.path) ?? 'image/jpeg';
    final bytes = await targetFile.readAsBytes();

    return Response.ok(
      bytes,
      headers: {
        'content-type': mimeType,
        'cache-control': 'public, max-age=86400',
      },
    );
  });

  return router;
}
