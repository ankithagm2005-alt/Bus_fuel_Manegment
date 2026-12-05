import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_client.dart';

class AuthUser {
  final int id;
  final String username;
  final String email;
  final String fullName;
  final String phoneNumber;
  final String role;
  final bool isActive;

  AuthUser({
    required this.id,
    required this.username,
    required this.email,
    required this.fullName,
    required this.phoneNumber,
    required this.role,
    required this.isActive,
  });

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      username: json['username']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      fullName: json['full_name']?.toString() ?? '',
      phoneNumber: json['phone_number']?.toString() ?? '',
      role: (json['role']?.toString() ?? '').toUpperCase(),
      isActive: json['is_active'] == true || json['is_active'] == 1,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'email': email,
        'full_name': fullName,
        'phone_number': phoneNumber,
        'role': role,
        'is_active': isActive,
      };
}

class AuthProvider extends ChangeNotifier {
  static const String _userKey = 'college_fuel_user';
  static const String _policiesKey = 'college_fuel_policies';

  AuthUser? _user;
  String? _token;
  Map<String, dynamic> _policies = {'vc_can_approve': false};
  bool _initializing = true;

  AuthUser? get user => _user;
  String? get token => _token;
  Map<String, dynamic> get policies => _policies;
  bool get initializing => _initializing;
  bool get isAuthenticated => _token != null && _token!.isNotEmpty && _user != null;

  bool get isAdmin => _user?.role == 'ADMIN';
  bool get isDriver => _user?.role == 'DRIVER';
  bool get isBunk => _user?.role == 'PETROL_BUNK';
  bool get isStudent => _user?.role == 'STUDENT';

  Future<void> init() async {
    _initializing = true;
    notifyListeners();
    await ApiClient.init();
    final prefs = await SharedPreferences.getInstance();
    final savedToken = ApiClient.token;
    final savedUserJson = prefs.getString(_userKey);
    final savedPolJson = prefs.getString(_policiesKey);

    if (savedToken != null && savedToken.isNotEmpty && savedUserJson != null) {
      _token = savedToken;
      try {
        _user = AuthUser.fromJson(jsonDecode(savedUserJson) as Map<String, dynamic>);
        if (savedPolJson != null) {
          _policies = jsonDecode(savedPolJson) as Map<String, dynamic>;
        }
        // Verify token is still valid
        final me = await ApiClient.get('/auth/me');
        if (me['user'] != null) {
          _user = AuthUser.fromJson(me['user'] as Map<String, dynamic>);
          await prefs.setString(_userKey, jsonEncode(_user!.toJson()));
        }
      } catch (_) {
        await logout();
      }
    }

    _initializing = false;
    notifyListeners();
  }

  Future<void> login(String identifier, String password) async {
    final res = await ApiClient.post('/auth/login', {
      'identifier': identifier,
      'password': password,
    });
    await _saveSession(res);
  }

  Future<void> studentLogin(String identifier, String password) async {
    final res = await ApiClient.post('/student/login', {
      'identifier': identifier,
      'password': password,
    });
    await _saveSession(res);
  }

  Future<void> setupInitialAdmin({
    required String username,
    required String email,
    required String fullName,
    required String phoneNumber,
    required String password,
  }) async {
    final res = await ApiClient.post('/auth/setup-initial-admin', {
      'username': username,
      'email': email,
      'full_name': fullName,
      'phone_number': phoneNumber,
      'password': password,
    });
    await _saveSession(res);
  }

  Future<void> _saveSession(Map<String, dynamic> res) async {
    final tok = res['access_token']?.toString() ?? '';
    final usrMap = res['user'] as Map<String, dynamic>;
    final polMap = (res['policies'] as Map<String, dynamic>?) ?? {'vc_can_approve': false};

    _token = tok;
    _user = AuthUser.fromJson(usrMap);
    _policies = polMap;

    await ApiClient.setToken(tok);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_userKey, jsonEncode(_user!.toJson()));
    await prefs.setString(_policiesKey, jsonEncode(_policies));
    notifyListeners();
  }

  Future<void> logout() async {
    _token = null;
    _user = null;
    _policies = {'vc_can_approve': false};
    await ApiClient.setToken(null);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_userKey);
    await prefs.remove(_policiesKey);
    notifyListeners();
  }
}
