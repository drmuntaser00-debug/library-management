import '../utils/type_parsers.dart';

/// الأدوار الوظيفية: عامة (مسؤول/مدير/موظف) + أدوار حسب النشاط
/// (مطبخ، كاشير، ويتر، صيدلي، أمين مخزن، استقبال، مدرب، محاسب).
enum UserRole {
  superAdmin,
  admin,
  employee,
  cashier,
  kitchen,
  waiter,
  pharmacist,
  stockkeeper,
  receptionist,
  coach,
  accountant;

  static UserRole fromString(String? value) {
    for (final role in UserRole.values) {
      if (role.name == value) return role;
    }
    if (value == 'manager') return UserRole.admin;
    return UserRole.employee;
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
      case UserRole.cashier:
        return 'كاشير';
      case UserRole.kitchen:
        return 'مطبخ';
      case UserRole.waiter:
        return 'ويتر';
      case UserRole.pharmacist:
        return 'صيدلي';
      case UserRole.stockkeeper:
        return 'أمين مخزن';
      case UserRole.receptionist:
        return 'استقبال';
      case UserRole.coach:
        return 'مدرب';
      case UserRole.accountant:
        return 'محاسب';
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
    this.jobTitle,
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

  /// المسمى الوظيفي (من الوظائف الجاهزة للنشاط) لتحديد شاشة البداية بعد الدخول.
  final String? jobTitle;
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
      jobTitle: map['job_title'] as String?,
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
        'job_title': jobTitle,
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
    String? jobTitle,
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
      jobTitle: jobTitle ?? this.jobTitle,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt,
    );
  }
}
