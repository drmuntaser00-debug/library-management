import '../utils/type_parsers.dart';

class Employee {
  const Employee({
    this.id,
    this.userId,
    required this.name,
    this.email,
    this.phone,
    this.position,
    this.salary = 0,
    this.isActive = true,
    this.hireDate,
    this.notes,
    this.branchId,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final int? id;
  final int? userId;
  final String name;
  final String? email;
  final String? phone;
  final String? position;
  final double salary;
  final bool isActive;
  final DateTime? hireDate;
  final String? notes;
  final int? branchId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  factory Employee.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return Employee(
      id: parseIntOrNull(map['id']),
      userId: parseIntOrNull(map['user_id']),
      name: (map['name'] as String?) ?? '',
      email: map['email'] as String?,
      phone: map['phone'] as String?,
      position: map['position'] as String?,
      salary: parseDouble(map['salary']),
      isActive: parseBool(map['is_active']),
      hireDate: parseDate(map['hire_date']),
      notes: map['notes'] as String?,
      branchId: parseIntOrNull(map['branch_id']),
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
      deletedAt: parseDate(map['deleted_at']),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        if (id != null) 'id': id,
        'user_id': userId,
        'name': name,
        'email': email,
        'phone': phone,
        'position': position,
        'salary': salary,
        'is_active': boolToInt(isActive),
        'hire_date': isoOrNull(hireDate),
        'notes': notes,
        'branch_id': branchId,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
        'deleted_at': isoOrNull(deletedAt),
      };

  Employee copyWith({
    String? name,
    String? email,
    String? phone,
    String? position,
    double? salary,
    bool? isActive,
    String? notes,
    int? branchId,
    bool clearBranch = false,
    DateTime? updatedAt,
  }) {
    return Employee(
      id: id,
      userId: userId,
      name: name ?? this.name,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      position: position ?? this.position,
      salary: salary ?? this.salary,
      isActive: isActive ?? this.isActive,
      hireDate: hireDate,
      notes: notes ?? this.notes,
      branchId: clearBranch ? null : (branchId ?? this.branchId),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt,
    );
  }
}
