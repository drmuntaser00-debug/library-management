import '../utils/type_parsers.dart';

enum UserRole {
  superAdmin,
  admin,
  employee;

  static UserRole fromString(String? value) {
    switch (value) {
      case 'superAdmin':
        return UserRole.superAdmin;
      case 'admin':
        return UserRole.admin;
      default:
        return UserRole.employee;
    }
  }

  String get value => name;

  String get labelAr {
    switch (this) {
      case UserRole.superAdmin:
        return 'مسؤول عام';
      case UserRole.admin:
        return 'مدير';
      case UserRole.employee:
        return 'موظف';
    }
  }
}

class User {
  const User({
    this.id,
    required this.username,
    this.email,
    this.fullName,
    this.phone,
    required this.passwordHash,
    required this.passwordSalt,
    required this.role,
    required this.isActive,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final int? id;
  final String username;
  final String? email;
  final String? fullName;
  final String? phone;
  final String passwordHash;
  final String passwordSalt;
  final UserRole role;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  String get displayName {
    final name = fullName?.trim() ?? '';
    return name.isNotEmpty ? name : username;
  }

  factory User.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return User(
      id: parseIntOrNull(map['id']),
      username: (map['username'] as String?) ?? '',
      email: map['email'] as String?,
      fullName: map['full_name'] as String?,
      phone: map['phone'] as String?,
      passwordHash: (map['password_hash'] as String?) ?? '',
      passwordSalt: (map['password_salt'] as String?) ?? '',
      role: UserRole.fromString(map['role'] as String?),
      isActive: parseBool(map['is_active']),
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
      deletedAt: parseDate(map['deleted_at']),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        if (id != null) 'id': id,
        'username': username,
        'email': email,
        'full_name': fullName,
        'phone': phone,
        'password_hash': passwordHash,
        'password_salt': passwordSalt,
        'role': role.value,
        'is_active': boolToInt(isActive),
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
        'deleted_at': isoOrNull(deletedAt),
      };

  User copyWith({
    String? fullName,
    String? email,
    String? phone,
    UserRole? role,
    bool? isActive,
    DateTime? updatedAt,
  }) {
    return User(
      id: id,
      username: username,
      email: email ?? this.email,
      fullName: fullName ?? this.fullName,
      phone: phone ?? this.phone,
      passwordHash: passwordHash,
      passwordSalt: passwordSalt,
      role: role ?? this.role,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt,
    );
  }
}
