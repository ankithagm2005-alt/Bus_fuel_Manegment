import '../utils/date_utils.dart';

class UserModel {
  final int id;
  final String username;
  final String email;
  final String fullName;
  final String? phoneNumber;
  final String role;
  final bool isActive;
  final dynamic createdAt;
  final dynamic updatedAt;

  UserModel({
    required this.id,
    required this.username,
    required this.email,
    required this.fullName,
    this.phoneNumber,
    required this.role,
    this.isActive = true,
    this.createdAt,
    this.updatedAt,
  });

  factory UserModel.fromMap(Map<String, dynamic> m) {
    return UserModel(
      id: int.parse(m['id'].toString()),
      username: m['username']?.toString() ?? '',
      email: m['email']?.toString() ?? '',
      fullName: m['full_name']?.toString() ?? '',
      phoneNumber: m['phone_number']?.toString(),
      role: (m['role']?.toString() ?? '').toUpperCase(),
      isActive: m['is_active'] == 1 || m['is_active'] == true || m['is_active']?.toString() == '1' || m['is_active']?.toString().toLowerCase() == 'true',
      createdAt: m['created_at'],
      updatedAt: m['updated_at'],
    );
  }

  Map<String, dynamic> toDict() {
    return {
      'id': id,
      'username': username,
      'email': email,
      'full_name': fullName,
      'phone_number': phoneNumber ?? '',
      'role': role,
      'is_active': isActive,
      'created_at': IstDateUtils.formatIsoUtc(createdAt),
      'created_at_ist': IstDateUtils.formatIstDateTime(createdAt),
      'updated_at': IstDateUtils.formatIsoUtc(updatedAt),
    };
  }
}
