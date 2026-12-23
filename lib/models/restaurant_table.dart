import '../utils/type_parsers.dart';

/// طاولة في مطعم/كافيه.
class RestaurantTable {
  const RestaurantTable({
    this.id,
    this.branchId,
    required this.number,
    this.name,
    this.capacity = 4,
    this.status = 'free',
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final int? id;
  final int? branchId;

  /// رقم الطاولة (نص حر مثل "1" أو "A2").
  final String number;
  final String? name;
  final int capacity;

  /// free / occupied / reserved.
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isFree => status == 'free';
  bool get isOccupied => status == 'occupied';
  bool get isReserved => status == 'reserved';

  String get displayName {
    final label = (name ?? '').trim();
    return label.isEmpty ? number : '$number - $label';
  }

  factory RestaurantTable.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return RestaurantTable(
      id: parseIntOrNull(map['id']),
      branchId: parseIntOrNull(map['branch_id']),
      number: (map['number'] as String?) ?? '',
      name: map['name'] as String?,
      capacity: parseInteger(map['capacity'], fallback: 4),
      status: (map['status'] as String?) ?? 'free',
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
      deletedAt: parseDate(map['deleted_at']),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        if (id != null) 'id': id,
        'branch_id': branchId,
        'number': number,
        'name': name,
        'capacity': capacity,
        'status': status,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
        'deleted_at': isoOrNull(deletedAt),
      };

  RestaurantTable copyWith({
    String? number,
    String? name,
    int? capacity,
    String? status,
    int? branchId,
    DateTime? updatedAt,
  }) {
    return RestaurantTable(
      id: id,
      branchId: branchId ?? this.branchId,
      number: number ?? this.number,
      name: name ?? this.name,
      capacity: capacity ?? this.capacity,
      status: status ?? this.status,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt,
    );
  }
}
