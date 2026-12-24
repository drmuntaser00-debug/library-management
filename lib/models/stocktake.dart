import '../utils/type_parsers.dart';

/// عملية جرد بالمخزون (جرد بالباركود).
class Stocktake {
  const Stocktake({
    this.id,
    required this.name,
    this.branchId,
    this.status = 'open',
    this.notes,
    required this.createdAt,
    required this.updatedAt,
    this.completedAt,
  });

  final int? id;
  final String name;
  final int? branchId;

  /// open | completed | cancelled
  final String status;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? completedAt;

  bool get isOpen => status == 'open';

  factory Stocktake.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return Stocktake(
      id: parseIntOrNull(map['id']),
      name: (map['name'] as String?) ?? '',
      branchId: parseIntOrNull(map['branch_id']),
      status: (map['status'] as String?) ?? 'open',
      notes: map['notes'] as String?,
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
      completedAt: parseDate(map['completed_at']),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        if (id != null) 'id': id,
        'name': name,
        'branch_id': branchId,
        'status': status,
        'notes': notes,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
        'completed_at': isoOrNull(completedAt),
      };

  Stocktake copyWith({
    String? name,
    String? status,
    String? notes,
    DateTime? updatedAt,
    DateTime? completedAt,
  }) {
    return Stocktake(
      id: id,
      name: name ?? this.name,
      branchId: branchId,
      status: status ?? this.status,
      notes: notes ?? this.notes,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      completedAt: completedAt ?? this.completedAt,
    );
  }
}

/// صنف داخل عملية جرد.
class StocktakeItem {
  const StocktakeItem({
    this.id,
    required this.stocktakeId,
    required this.productId,
    required this.productName,
    this.expectedQty = 0,
    this.countedQty = 0,
    this.barcode,
    this.unit,
    required this.createdAt,
    required this.updatedAt,
  });

  final int? id;
  final int stocktakeId;
  final int productId;
  final String productName;
  final double expectedQty;
  final double countedQty;
  final String? barcode;
  final String? unit;
  final DateTime createdAt;
  final DateTime updatedAt;

  double get difference {
    final value = countedQty - expectedQty;
    return value;
  }

  bool get isCounted => countedQty > 0 || countedQty != expectedQty;

  factory StocktakeItem.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return StocktakeItem(
      id: parseIntOrNull(map['id']),
      stocktakeId: parseInteger(map['stocktake_id']),
      productId: parseInteger(map['product_id']),
      productName: (map['product_name'] as String?) ?? '',
      expectedQty: parseDouble(map['expected_qty']),
      countedQty: parseDouble(map['counted_qty']),
      barcode: map['barcode'] as String?,
      unit: map['unit'] as String?,
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        if (id != null) 'id': id,
        'stocktake_id': stocktakeId,
        'product_id': productId,
        'product_name': productName,
        'expected_qty': expectedQty,
        'counted_qty': countedQty,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };
}
