import '../utils/type_parsers.dart';

/// فرع من فروع المكتبة؛ تُنسب إليه المشتركون والمنتجات والمبيعات.
class Branch {
  const Branch({
    this.id,
    required this.name,
    this.code,
    this.address,
    this.phone,
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final int? id;
  final String name;
  final String? code;
  final String? address;
  final String? phone;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  factory Branch.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return Branch(
      id: parseIntOrNull(map['id']),
      name: (map['name'] as String?) ?? '',
      code: map['code'] as String?,
      address: map['address'] as String?,
      phone: map['phone'] as String?,
      isActive: parseBool(map['is_active']),
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
      deletedAt: parseDate(map['deleted_at']),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        if (id != null) 'id': id,
        'name': name,
        'code': code,
        'address': address,
        'phone': phone,
        'is_active': boolToInt(isActive),
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
        'deleted_at': isoOrNull(deletedAt),
      };

  Branch copyWith({
    String? name,
    String? code,
    String? address,
    String? phone,
    bool? isActive,
    DateTime? updatedAt,
  }) {
    return Branch(
      id: id,
      name: name ?? this.name,
      code: code ?? this.code,
      address: address ?? this.address,
      phone: phone ?? this.phone,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt,
    );
  }
}
