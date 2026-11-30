import 'dart:convert';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../db.dart';
import '../middleware/auth_middleware.dart';
import '../models/user_model.dart';
import '../utils/auth_helpers.dart';
import '../utils/date_utils.dart';
import '../utils/response_utils.dart';

Router userRoutes() {
  final router = Router();

  // GET /api/users
  router.get('/', (Request request) async {
    final authErr = checkRole(request, ['ADMIN']);
    if (authErr != null) return authErr;

    String where = '1=1';
    final params = <String, dynamic>{};

    final role = request.url.queryParameters['role'];
    if (role != null && role.isNotEmpty) {
      where += ' AND role = :r';
      params['r'] = role.toUpperCase();
    }

    final isActive = request.url.queryParameters['is_active'];
    if (isActive != null && isActive.isNotEmpty) {
      where += ' AND is_active = :act';
      params['act'] = (isActive.toLowerCase() == 'true' || isActive == '1') ? 1 : 0;
    }

    final rows = await DB.queryRows('SELECT * FROM users WHERE $where ORDER BY id ASC', params);
    final users = rows.map((r) => UserModel.fromMap(r).toDict()).toList();
    return jsonResponse({'users': users});
  });

  // POST /api/users
  router.post('/', (Request request) async {
    final authErr = checkRole(request, ['ADMIN']);
    if (authErr != null) return authErr;
    final admin = getCurrentUser(request)!;

    final body = await request.readAsString();
    final data = jsonDecode(body) as Map<String, dynamic>;

    final username = data['username']?.toString().trim() ?? '';
    final email = data['email']?.toString().trim().toLowerCase() ?? '';
    final fullName = data['full_name']?.toString().trim() ?? '';
    final phoneNumber = data['phone_number']?.toString().trim() ?? '';
    final role = (data['role']?.toString() ?? 'DRIVER').trim().toUpperCase();
    final password = data['password']?.toString() ?? '';

    if (!['ADMIN', 'DRIVER', 'PETROL_BUNK'].contains(role)) {
      return errorResponse('Invalid role. Must be ADMIN, DRIVER, or PETROL_BUNK.');
    }
    if (username.isEmpty || email.isEmpty || fullName.isEmpty || password.isEmpty) {
      return errorResponse('Username, email, full name, and initial password are required.');
    }
    if (password.length < 8) {
      return errorResponse('Password must be at least 8 characters long.');
    }

    final existingUser = await DB.queryOne('SELECT id FROM users WHERE username = :u', {'u': username});
    if (existingUser != null) {
      return errorResponse('Username is already taken.');
    }

    final existingEmail = await DB.queryOne('SELECT id FROM users WHERE email = :e', {'e': email});
    if (existingEmail != null) {
      return errorResponse('Email address is already in use.');
    }

    final hash = AuthHelpers.hashPassword(password);
    final now = IstDateUtils.nowUtc();
    final nowStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

    await DB.execute(
      'INSERT INTO users (username, email, password_hash, full_name, phone_number, role, is_active, created_at, updated_at) '
      'VALUES (:u, :e, :h, :fn, :pn, :r, 1, :ca, :ua)',
      {
        'u': username,
        'e': email,
        'h': hash,
        'fn': fullName,
        'pn': phoneNumber,
        'r': role,
        'ca': nowStr,
        'ua': nowStr,
      },
    );

    final inserted = await DB.queryOne('SELECT * FROM users WHERE username = :u', {'u': username});
    final userModel = UserModel.fromMap(inserted!);

    await AuthHelpers.logAuditAction(
      userId: admin.id,
      action: 'USER_CREATED',
      entityType: 'USER',
      entityId: userModel.id,
      details: 'Created $role user: $username ($fullName)',
    );

    return jsonResponse({
      'message': 'User $username created successfully with role $role.',
      'user': userModel.toDict(),
    }, statusCode: 201);
  });

  // PUT /api/users/<id>/status
  router.put('/<id|[0-9]+>/status', (Request request, String id) async {
    final authErr = checkRole(request, ['ADMIN']);
    if (authErr != null) return authErr;
    final admin = getCurrentUser(request)!;

    final targetId = int.tryParse(id) ?? 0;
    if (targetId == admin.id) {
      return errorResponse('You cannot deactivate your own administrative account.', statusCode: 400);
    }

    final userRow = await DB.queryOne('SELECT * FROM users WHERE id = :id', {'id': targetId});
    if (userRow == null) {
      return errorResponse('User not found', statusCode: 404);
    }

    final body = await request.readAsString();
    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {}

    bool newStatus;
    if (data.containsKey('is_active')) {
      newStatus = data['is_active'] == true || data['is_active'] == 1;
    } else {
      newStatus = !(userRow['is_active'] == 1 || userRow['is_active'] == true);
    }

    await DB.execute('UPDATE users SET is_active = :act, updated_at = NOW() WHERE id = :id', {'act': newStatus ? 1 : 0, 'id': targetId});

    final updatedRow = await DB.queryOne('SELECT * FROM users WHERE id = :id', {'id': targetId});
    final userModel = UserModel.fromMap(updatedRow!);

    await AuthHelpers.logAuditAction(
      userId: admin.id,
      action: 'USER_STATUS_UPDATED',
      entityType: 'USER',
      entityId: targetId,
      details: 'Set user ${userModel.username} active status to ${userModel.isActive}',
    );

    return jsonResponse({
      'message': 'User ${userModel.username} status updated to ${userModel.isActive ? "Active" : "Inactive"}.',
      'user': userModel.toDict(),
    });
  });

  // PUT /api/users/<id>/reset-password
  router.put('/<id|[0-9]+>/reset-password', (Request request, String id) async {
    final authErr = checkRole(request, ['ADMIN']);
    if (authErr != null) return authErr;
    final admin = getCurrentUser(request)!;

    final targetId = int.tryParse(id) ?? 0;
    final userRow = await DB.queryOne('SELECT * FROM users WHERE id = :id', {'id': targetId});
    if (userRow == null) {
      return errorResponse('User not found', statusCode: 404);
    }

    final body = await request.readAsString();
    final data = jsonDecode(body) as Map<String, dynamic>;
    final newPassword = data['new_password']?.toString() ?? '';

    if (newPassword.length < 8) {
      return errorResponse('New password must be at least 8 characters long.', statusCode: 400);
    }

    final newHash = AuthHelpers.hashPassword(newPassword);
    await DB.execute('UPDATE users SET password_hash = :h, updated_at = NOW() WHERE id = :id', {'h': newHash, 'id': targetId});

    await AuthHelpers.logAuditAction(
      userId: admin.id,
      action: 'ADMIN_PASSWORD_RESET',
      entityType: 'USER',
      entityId: targetId,
      details: 'Admin ${admin.username} reset password for user ${userRow['username']}',
    );

    return jsonResponse({'message': 'Password for user ${userRow['username']} successfully reset.'});
  });

  return router;
}
