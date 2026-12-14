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

  // POST /api/users (Create Driver or Petrol Bunk account)
  router.post('/', (Request request) async {
    final authErr = checkRole(request, ['ADMIN']);
    if (authErr != null) return authErr;
    final admin = getCurrentUser(request)!;

    final body = await request.readAsString();
    Map<String, dynamic> data;
    try {
      data = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      return errorResponse('Malformed JSON body.', statusCode: 400);
    }

    final username = data['username']?.toString().trim() ?? '';
    final email = data['email']?.toString().trim().toLowerCase() ?? '';
    final fullName = data['full_name']?.toString().trim() ?? '';
    final phoneNumber = data['phone_number']?.toString().trim() ?? '';
    final role = (data['role']?.toString() ?? 'DRIVER').trim().toUpperCase();
    final password = data['password']?.toString() ?? '';

    if (!['DRIVER', 'PETROL_BUNK', 'STUDENT'].contains(role)) {
      return errorResponse('Invalid role permission. Must be DRIVER, PETROL_BUNK, or STUDENT.');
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

    if (role == 'STUDENT') {
      await DB.execute(
        'INSERT IGNORE INTO student_profiles (user_id, selected_stop_name) VALUES (:uid, NULL)',
        {'uid': userModel.id},
      );
    }

    await AuthHelpers.logAuditAction(
      userId: admin.id,
      userRole: admin.role,
      action: 'USER_CREATED',
      entityType: 'USER',
      entityId: userModel.id,
      moduleName: 'User Accounts',
      previousState: null,
      newState: {
        'username': username,
        'full_name': fullName,
        'role': role,
        'is_active': true,
      },
      details: 'Created $role account: $username ($fullName)',
    );

    return jsonResponse({
      'message': 'User $username created successfully with role $role.',
      'user': userModel.toDict(),
    }, statusCode: 201);
  });

  // PUT /api/users/<id> (Update account details / role permission)
  router.put('/<id|[0-9]+>', (Request request, String id) async {
    final authErr = checkRole(request, ['ADMIN']);
    if (authErr != null) return authErr;
    final admin = getCurrentUser(request)!;

    final targetId = int.tryParse(id) ?? 0;
    final userRow = await DB.queryOne('SELECT * FROM users WHERE id = :id', {'id': targetId});
    if (userRow == null) {
      return errorResponse('User not found', statusCode: 404);
    }
    final oldUser = UserModel.fromMap(userRow);

    final body = await request.readAsString();
    Map<String, dynamic> data;
    try {
      data = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      return errorResponse('Malformed JSON body.', statusCode: 400);
    }

    final fullName = (data['full_name']?.toString().trim() ?? oldUser.fullName);
    final email = (data['email']?.toString().trim().toLowerCase() ?? oldUser.email);
    final phone = (data['phone_number']?.toString().trim() ?? oldUser.phoneNumber ?? '');
    final requestedRole = (data['role']?.toString().trim().toUpperCase() ?? oldUser.role);

    if (fullName.isEmpty || email.isEmpty) {
      return errorResponse('Full name and email are required.');
    }

    if (oldUser.role != 'ADMIN' && !['DRIVER', 'PETROL_BUNK', 'STUDENT'].contains(requestedRole)) {
      return errorResponse('Invalid role permission. Must be DRIVER, PETROL_BUNK, or STUDENT.');
    }

    final effectiveRole = oldUser.role == 'ADMIN' ? 'ADMIN' : requestedRole;

    final existingEmail = await DB.queryOne(
      'SELECT id FROM users WHERE email = :e AND id != :id',
      {'e': email, 'id': targetId},
    );
    if (existingEmail != null) {
      return errorResponse('Email address is already in use by another account.');
    }

    await DB.execute(
      'UPDATE users SET full_name = :fn, email = :e, phone_number = :pn, role = :r, updated_at = NOW() WHERE id = :id',
      {'fn': fullName, 'e': email, 'pn': phone, 'r': effectiveRole, 'id': targetId},
    );

    final updatedRow = await DB.queryOne('SELECT * FROM users WHERE id = :id', {'id': targetId});
    final updatedUser = UserModel.fromMap(updatedRow!);
    final roleChanged = oldUser.role != updatedUser.role;

    await AuthHelpers.logAuditAction(
      userId: admin.id,
      userRole: admin.role,
      action: roleChanged ? 'USER_ROLE_CHANGED' : 'USER_UPDATED',
      entityType: 'USER',
      entityId: targetId,
      moduleName: 'User Accounts',
      previousState: {
        'full_name': oldUser.fullName,
        'email': oldUser.email,
        'role': oldUser.role,
      },
      newState: {
        'full_name': updatedUser.fullName,
        'email': updatedUser.email,
        'role': updatedUser.role,
      },
      details: roleChanged
          ? 'Changed role permission for ${updatedUser.username} from ${oldUser.role} to ${updatedUser.role}'
          : 'Updated account details for ${updatedUser.username} ($fullName)',
    );

    return jsonResponse({
      'message': 'Account ${updatedUser.username} updated successfully.',
      'user': updatedUser.toDict(),
    });
  });

  // DELETE /api/users/<id>
  router.delete('/<id|[0-9]+>', (Request request, String id) async {
    final authErr = checkRole(request, ['ADMIN']);
    if (authErr != null) return authErr;
    final admin = getCurrentUser(request)!;

    final targetId = int.tryParse(id) ?? 0;
    if (targetId == admin.id) {
      return errorResponse('You cannot delete your own administrative account.', statusCode: 400);
    }

    final userRow = await DB.queryOne('SELECT * FROM users WHERE id = :id', {'id': targetId});
    if (userRow == null) {
      return errorResponse('User not found', statusCode: 404);
    }
    final oldUser = UserModel.fromMap(userRow);

    final ticketRef = await DB.queryOne(
      'SELECT COUNT(*) as cnt FROM fuel_tickets WHERE driver_id = :id OR bunk_user_id = :id OR reviewed_by = :id',
      {'id': targetId},
    );
    final recRef = await DB.queryOne(
      'SELECT COUNT(*) as cnt FROM fuel_records WHERE driver_id = :id OR reviewed_by = :id',
      {'id': targetId},
    );
    final billRef = await DB.queryOne(
      'SELECT COUNT(*) as cnt FROM bunk_scanned_bills WHERE driver_id = :id OR bunk_user_id = :id',
      {'id': targetId},
    );

    final hasHistory = (int.tryParse(ticketRef?['cnt']?.toString() ?? '0') ?? 0) > 0 ||
        (int.tryParse(recRef?['cnt']?.toString() ?? '0') ?? 0) > 0 ||
        (int.tryParse(billRef?['cnt']?.toString() ?? '0') ?? 0) > 0;

    if (hasHistory) {
      return errorResponse(
        'Cannot delete ${oldUser.username} because fuel tickets or scanned bills reference this account. Deactivate the account instead.',
        statusCode: 409,
      );
    }

    final uBus = await DB.queryOne('SELECT bus_route FROM buses WHERE assigned_driver_id = :id LIMIT 1', {'id': targetId});
    await DB.execute('UPDATE buses SET assigned_driver_id = NULL WHERE assigned_driver_id = :id', {'id': targetId});
    await DB.execute('DELETE FROM users WHERE id = :id', {'id': targetId});

    await AuthHelpers.logAuditAction(
      userId: admin.id,
      userRole: admin.role,
      action: 'USER_DELETED',
      entityType: 'USER',
      entityId: targetId,
      moduleName: 'User Accounts',
      busRoute: uBus?['bus_route']?.toString(),
      previousState: {
        'username': oldUser.username,
        'full_name': oldUser.fullName,
        'role': oldUser.role,
      },
      newState: null,
      details: 'Deleted user account ${oldUser.username} (${oldUser.fullName}, ${oldUser.role})',
    );

    return jsonResponse({'message': 'Account ${oldUser.username} deleted successfully.'});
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
    final oldUser = UserModel.fromMap(userRow);

    final body = await request.readAsString();
    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {}

    bool newStatus;
    if (data.containsKey('is_active')) {
      newStatus = data['is_active'] == true || data['is_active'] == 1;
    } else {
      newStatus = !oldUser.isActive;
    }

    await DB.execute('UPDATE users SET is_active = :act, updated_at = NOW() WHERE id = :id', {'act': newStatus ? 1 : 0, 'id': targetId});

    final updatedRow = await DB.queryOne('SELECT * FROM users WHERE id = :id', {'id': targetId});
    final userModel = UserModel.fromMap(updatedRow!);

    await AuthHelpers.logAuditAction(
      userId: admin.id,
      userRole: admin.role,
      action: 'USER_STATUS_UPDATED',
      entityType: 'USER',
      entityId: targetId,
      moduleName: 'User Accounts',
      previousState: {'is_active': oldUser.isActive},
      newState: {'is_active': userModel.isActive},
      details: 'Set user ${userModel.username} active status to ${userModel.isActive ? "Active" : "Inactive"}',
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
    Map<String, dynamic> data;
    try {
      data = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      return errorResponse('Malformed JSON body.', statusCode: 400);
    }
    final newPassword = data['new_password']?.toString() ?? '';

    if (newPassword.length < 8) {
      return errorResponse('New password must be at least 8 characters long.', statusCode: 400);
    }

    final newHash = AuthHelpers.hashPassword(newPassword);
    await DB.execute('UPDATE users SET password_hash = :h, updated_at = NOW() WHERE id = :id', {'h': newHash, 'id': targetId});

    await AuthHelpers.logAuditAction(
      userId: admin.id,
      userRole: admin.role,
      action: 'ADMIN_PASSWORD_RESET',
      entityType: 'USER',
      entityId: targetId,
      moduleName: 'User Accounts',
      previousState: {'password': '***'},
      newState: {'password': 'Reset by Admin'},
      details: 'Admin ${admin.username} reset password for user ${userRow['username']}',
    );

    return jsonResponse({'message': 'Password for user ${userRow['username']} successfully reset.'});
  });

  return router;
}
