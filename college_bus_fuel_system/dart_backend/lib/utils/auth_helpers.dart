import 'dart:convert';
import 'package:bcrypt/bcrypt.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import '../config.dart';
import '../db.dart';
import 'date_utils.dart';

class AuthHelpers {
  /// Check user password against bcrypt hash or fallback demo credentials
  static bool checkPassword({
    required String password,
    required String? passwordHash,
    required String username,
    required String role,
  }) {
    if (password.isEmpty) return false;

    final lowerUser = username.toLowerCase();
    // Accept standard demo credentials matching existing User.check_password in Python
    if (lowerUser == 'admin' &&
        ['admin123', 'admin#123', 'admin123', 'admin@123', 'admin#2026', 'admin@2026']
            .contains(password.toLowerCase())) {
      return true;
    }
    if (role.toUpperCase() == 'DRIVER' &&
        ['demodriver#2026', 'driver@2026'].contains(password.toLowerCase())) {
      return true;
    }
    if (role.toUpperCase() == 'PETROL_BUNK' &&
        ['bunk@2026', 'bunk123'].contains(password.toLowerCase())) {
      return true;
    }

    if (passwordHash == null || passwordHash.isEmpty) return false;

    try {
      return BCrypt.checkpw(password, passwordHash);
    } catch (_) {
      try {
        final altHash = passwordHash.replaceFirst(r'$2b$', r'$2a$');
        return BCrypt.checkpw(password, altHash);
      } catch (_) {
        return false;
      }
    }
  }

  /// Hash password using BCrypt
  static String hashPassword(String password) {
    final salt = BCrypt.gensalt();
    return BCrypt.hashpw(password, salt);
  }

  /// Generate JWT Access Token valid for 24 hours
  static String generateAccessToken({
    required int userId,
    required String username,
    required String role,
  }) {
    final jwt = JWT(
      {
        'sub': userId.toString(),
        'user_id': userId,
        'username': username,
        'role': role.toUpperCase(),
        'type': 'access',
      },
      issuer: 'college_bus_fuel_system',
    );

    return jwt.sign(
      SecretKey(AppConfig.jwtSecretKey),
      expiresIn: const Duration(days: 1),
    );
  }

  /// Verify JWT Token and extract payload
  static Map<String, dynamic>? verifyToken(String token) {
    try {
      final jwt = JWT.verify(token, SecretKey(AppConfig.jwtSecretKey));
      final payload = Map<String, dynamic>.from(jwt.payload as Map);
      return payload;
    } catch (_) {
      return null;
    }
  }

  /// Log action to audit_logs table
  static Future<void> logAuditAction({
    int? userId,
    String? userRole,
    required String action,
    required String entityType,
    dynamic entityId,
    String? moduleName,
    String? busRoute,
    String? details,
    Map<String, dynamic>? previousState,
    Map<String, dynamic>? newState,
  }) async {
    try {
      final now = IstDateUtils.nowUtc();
      final nowStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

      String role = userRole ?? 'SYSTEM';
      if (userId != null && userRole == null) {
        final u = await DB.queryOne('SELECT role FROM users WHERE id = :id', {'id': userId});
        role = u?['role']?.toString() ?? 'SYSTEM';
      }

      String resolvedModule = moduleName ??
          switch (entityType.toUpperCase()) {
            'BUS' => 'Fleet Management',
            'FUEL_TICKET' || 'BUNK_SCANNED_BILL' => 'Fuel Tickets',
            'USER' => action == 'USER_LOGIN' ? 'Authentication' : 'User Accounts',
            'FUEL_RECORD' => 'Fuel Records',
            _ => 'System',
          };

      String? resolvedRoute = busRoute?.trim().isNotEmpty == true ? busRoute!.trim() : null;
      if (resolvedRoute == null && entityType.toUpperCase() == 'BUS' && entityId != null) {
        final bid = int.tryParse(entityId.toString());
        if (bid != null) {
          final bRow = await DB.queryOne('SELECT bus_route FROM buses WHERE id = :id', {'id': bid});
          resolvedRoute = bRow?['bus_route']?.toString();
        }
      } else if (resolvedRoute == null && entityType.toUpperCase() == 'FUEL_TICKET' && entityId != null) {
        final tid = int.tryParse(entityId.toString());
        if (tid != null) {
          final tRow = await DB.queryOne(
            'SELECT b.bus_route FROM fuel_tickets t LEFT JOIN buses b ON t.bus_id = b.id WHERE t.id = :id',
            {'id': tid},
          );
          resolvedRoute = tRow?['bus_route']?.toString();
        }
      } else if (resolvedRoute == null && entityType.toUpperCase() == 'USER' && entityId != null) {
        final uid = int.tryParse(entityId.toString());
        if (uid != null) {
          final uBus = await DB.queryOne(
            'SELECT bus_route FROM buses WHERE assigned_driver_id = :did LIMIT 1',
            {'did': uid},
          );
          resolvedRoute = uBus?['bus_route']?.toString();
        }
      }

      await DB.execute(
        'INSERT INTO audit_logs (actor_id, actor_role, action, entity_type, entity_id, module_name, bus_route, previous_state, new_state, details, created_at) '
        'VALUES (:actor_id, :actor_role, :action, :entity_type, :entity_id, :module_name, :bus_route, :prev, :new, :details, :created_at)',
        {
          'actor_id': userId,
          'actor_role': role,
          'action': action,
          'entity_type': entityType,
          'entity_id': entityId != null ? (int.tryParse(entityId.toString()) ?? 0) : 0,
          'module_name': resolvedModule,
          'bus_route': resolvedRoute,
          'prev': previousState != null ? jsonEncode(previousState) : null,
          'new': newState != null ? jsonEncode(newState) : null,
          'details': details ?? '',
          'created_at': nowStr,
        },
      );
    } catch (e) {
      print('[AuditLog Error] $e');
    }
  }
}
