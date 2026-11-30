import 'dart:convert';
import 'package:shelf/shelf.dart';
import '../utils/auth_helpers.dart';
import '../db.dart';

class UserContext {
  final int id;
  final String username;
  final String email;
  final String fullName;
  final String role;
  final String? phoneNumber;
  final bool isActive;

  UserContext({
    required this.id,
    required this.username,
    required this.email,
    required this.fullName,
    required this.role,
    this.phoneNumber,
    this.isActive = true,
  });

  factory UserContext.fromMap(Map<String, dynamic> map) {
    return UserContext(
      id: int.parse(map['id'].toString()),
      username: map['username'].toString(),
      email: map['email'].toString(),
      fullName: map['full_name']?.toString() ?? '',
      role: (map['role']?.toString() ?? '').toUpperCase(),
      phoneNumber: map['phone_number']?.toString(),
      isActive: map['is_active'] == 1 || map['is_active'] == true || map['is_active']?.toString() == '1' || map['is_active']?.toString().toLowerCase() == 'true',
    );
  }
}

UserContext? getCurrentUser(Request request) {
  return request.context['current_user'] as UserContext?;
}

Middleware authExtractor() {
  return (Handler innerHandler) {
    return (Request request) async {
      String? token;
      final authHeader = request.headers['authorization'] ?? request.headers['Authorization'];
      if (authHeader != null && authHeader.toLowerCase().startsWith('bearer ')) {
        token = authHeader.substring(7).trim();
      } else if (request.url.queryParameters.containsKey('token')) {
        token = request.url.queryParameters['token'];
      }

      if (token != null && token.isNotEmpty) {
        final payload = AuthHelpers.verifyToken(token);
        if (payload != null && payload['user_id'] != null) {
          final userId = int.tryParse(payload['user_id'].toString());
          if (userId != null) {
            final userRow = await DB.queryOne('SELECT * FROM users WHERE id = :id AND is_active = 1', {'id': userId});
            if (userRow != null) {
              final user = UserContext.fromMap(userRow);
              final updatedReq = request.change(context: {
                'current_user': user,
                'user_id': user.id,
                'user_role': user.role,
              });
              return await innerHandler(updatedReq);
            }
          }
        }
      }

      return await innerHandler(request);
    };
  };
}

Response? checkRole(Request request, List<String> allowedRoles) {
  final user = getCurrentUser(request);
  if (user == null) {
    return Response(401,
      body: jsonEncode({'error': 'Authentication required. Missing or expired session token.'}),
      headers: {'content-type': 'application/json'},
    );
  }

  final normalizedRoles = allowedRoles.map((r) => r.toUpperCase()).toList();
  if (!normalizedRoles.contains(user.role)) {
    return Response(403,
      body: jsonEncode({'error': 'Forbidden. You do not have permission to access this resource.'}),
      headers: {'content-type': 'application/json'},
    );
  }

  return null;
}
