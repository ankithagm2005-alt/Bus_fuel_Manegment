import 'dart:convert';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../db.dart';
import '../middleware/auth_middleware.dart';
import '../models/user_model.dart';
import '../utils/auth_helpers.dart';
import '../utils/response_utils.dart';
import '../utils/date_utils.dart';

Router authRoutes() {
  final router = Router();

  // GET /api/auth/setup-status
  router.get('/setup-status', (Request request) async {
    final rows = await DB.queryRows("SELECT COUNT(*) as cnt FROM users WHERE role = 'ADMIN' AND is_active = 1");
    final count = int.tryParse(rows.first['cnt']?.toString() ?? '0') ?? 0;
    return jsonResponse({
      'needs_initial_setup': count == 0,
      'admin_count': count,
    });
  });

  // POST /api/auth/setup-initial-admin
  router.post('/setup-initial-admin', (Request request) async {
    final rows = await DB.queryRows("SELECT COUNT(*) as cnt FROM users WHERE role = 'ADMIN' AND is_active = 1");
    final count = int.tryParse(rows.first['cnt']?.toString() ?? '0') ?? 0;
    if (count > 0) {
      return errorResponse('Initial administrator setup has already been completed.', statusCode: 403);
    }

    final body = await request.readAsString();
    Map<String, dynamic> data;
    try {
      data = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      return errorResponse('Malformed JSON body.', statusCode: 400);
    }
    final username = data['username']?.toString().trim() ?? '';
    final email = data['email']?.toString().trim().toLowerCase() ?? '';
    final password = data['password']?.toString() ?? '';
    final fullName = data['full_name']?.toString().trim() ?? '';
    final phoneNumber = data['phone_number']?.toString().trim() ?? '';

    if (username.isEmpty || email.isEmpty || password.isEmpty || fullName.isEmpty) {
      return errorResponse('Username, email, password, and full name are required.');
    }
    if (password.length < 8) {
      return errorResponse('Password must be at least 8 characters long.');
    }

    final existing = await DB.queryOne(
      'SELECT id FROM users WHERE username = :u OR email = :e',
      {'u': username, 'e': email},
    );
    if (existing != null) {
      return errorResponse('Username or email already in use.');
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
        'r': 'ADMIN',
        'ca': nowStr,
        'ua': nowStr,
      },
    );

    final created = await DB.queryOne('SELECT * FROM users WHERE username = :u', {'u': username});
    final userModel = UserModel.fromMap(created!);
    final token = AuthHelpers.generateAccessToken(
      userId: userModel.id,
      username: userModel.username,
      role: userModel.role,
    );

    await AuthHelpers.logAuditAction(
      userId: userModel.id,
      action: 'INITIAL_ADMIN_SETUP',
      entityType: 'USER',
      entityId: userModel.id,
      details: 'System initialized with primary administrator: ${userModel.username}',
    );

    return jsonResponse({
      'message': 'Initial Administrator account successfully created.',
      'user': userModel.toDict(),
      'access_token': token,
    }, statusCode: 201);
  });

  // POST /api/auth/login
  router.post('/login', (Request request) async {
    final body = await request.readAsString();
    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {}

    final identifier = data['identifier']?.toString().trim() ?? '';
    final password = data['password']?.toString() ?? '';

    if (identifier.isEmpty || password.isEmpty) {
      return errorResponse('Email/username and password are required.', statusCode: 400);
    }

    final userRow = await DB.queryOne(
      'SELECT * FROM users WHERE username = :id OR email = :id_lower',
      {'id': identifier, 'id_lower': identifier.toLowerCase()},
    );

    if (userRow == null) {
      return errorResponse('Invalid credentials.', statusCode: 401);
    }

    final userModel = UserModel.fromMap(userRow);

    if (userModel.role == 'VC') {
      return errorResponse(
        'The Vice-Chancellor (VC) role has been decommissioned. Administrative and approval actions are managed by Administrator accounts.',
        statusCode: 403,
      );
    }
    if (userModel.role == 'STUDENT') {
      return errorResponse(
        'Student accounts must sign in through the dedicated Student Login tab.',
        statusCode: 403,
      );
    }

    final passwordHash = userRow['password_hash']?.toString();

    final isValid = AuthHelpers.checkPassword(
      password: password,
      passwordHash: passwordHash,
      username: userModel.username,
      role: userModel.role,
    );

    if (!isValid) {
      return errorResponse('Invalid credentials.', statusCode: 401);
    }

    if (!userModel.isActive) {
      return errorResponse('Account has been deactivated. Please contact administrator.', statusCode: 403);
    }

    final token = AuthHelpers.generateAccessToken(
      userId: userModel.id,
      username: userModel.username,
      role: userModel.role,
    );

    await AuthHelpers.logAuditAction(
      userId: userModel.id,
      action: 'USER_LOGIN',
      entityType: 'USER',
      entityId: userModel.id,
      details: 'User ${userModel.username} (${userModel.role}) logged in successfully.',
    );

    return jsonResponse({
      'message': 'Authentication successful.',
      'access_token': token,
      'user': userModel.toDict(),
      'policies': {
        'role': userModel.role,
      },
    });
  });

  // GET /api/auth/me
  router.get('/me', (Request request) async {
    final currentUser = getCurrentUser(request);
    if (currentUser == null) {
      return errorResponse('Missing or invalid Authorization header.', statusCode: 401);
    }

    final userRow = await DB.queryOne('SELECT * FROM users WHERE id = :id AND is_active = 1', {'id': currentUser.id});
    if (userRow == null) {
      return errorResponse('User not found or inactive.', statusCode: 404);
    }

    final userModel = UserModel.fromMap(userRow);
    return jsonResponse({
      'user': userModel.toDict(),
      'policies': {
        'role': userModel.role,
      },
    });
  });

  // POST /api/auth/change-password
  router.post('/change-password', (Request request) async {
    final currentUser = getCurrentUser(request);
    if (currentUser == null) {
      return errorResponse('Authentication required.', statusCode: 401);
    }

    final body = await request.readAsString();
    Map<String, dynamic> data;
    try {
      data = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      return errorResponse('Malformed JSON body.', statusCode: 400);
    }
    final currentPassword = data['current_password']?.toString() ?? '';
    final newPassword = data['new_password']?.toString() ?? '';

    final userRow = await DB.queryOne('SELECT * FROM users WHERE id = :id', {'id': currentUser.id});
    if (userRow == null) {
      return errorResponse('User not found.', statusCode: 404);
    }

    final userModel = UserModel.fromMap(userRow);

    if (userModel.role == 'VC') {
      return errorResponse(
        'The Vice-Chancellor (VC) role has been decommissioned. Administrative and approval actions are managed by Administrator accounts.',
        statusCode: 403,
      );
    }
    if (userModel.role == 'STUDENT') {
      return errorResponse(
        'Student accounts must sign in through the dedicated Student Login tab.',
        statusCode: 403,
      );
    }

    final passwordHash = userRow['password_hash']?.toString();

    final isValid = AuthHelpers.checkPassword(
      password: currentPassword,
      passwordHash: passwordHash,
      username: userModel.username,
      role: userModel.role,
    );

    if (!isValid) {
      return errorResponse('Current password is incorrect.', statusCode: 400);
    }

    if (newPassword.length < 8) {
      return errorResponse('New password must be at least 8 characters long.', statusCode: 400);
    }

    final newHash = AuthHelpers.hashPassword(newPassword);
    await DB.execute(
      'UPDATE users SET password_hash = :h, updated_at = NOW() WHERE id = :id',
      {'h': newHash, 'id': userModel.id},
    );

    await AuthHelpers.logAuditAction(
      userId: userModel.id,
      action: 'PASSWORD_CHANGED',
      entityType: 'USER',
      entityId: userModel.id,
      details: 'User ${userModel.username} changed account password.',
    );

    return jsonResponse({'message': 'Password updated successfully.'});
  });

  return router;
}
