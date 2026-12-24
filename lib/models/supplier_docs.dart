import '../utils/type_parsers.dart';

/// عرض سعر من مورد لصنف معين.
class SupplierQuote {
  const SupplierQuote({
    this.id,
    this.supplierId,
    required this.supplierName,
    this.productId,
    required this.productName,
    this.quantity = 1,
    this.unitPrice = 0,
    this.validUntil,
    this.notes,
    this.status = 'open',
    required this.createdAt,
    required this.updatedAt,
  });

  final int? id;
  final int? supplierId;
  final String supplierName;
  final int? productId;
  final String productName;
  final double quantity;
  final double unitPrice;
  final DateTime? validUntil;
  final String? notes;

  /// open | accepted | rejected | expired
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;

  double get total => quantity * unitPrice;

  bool get isExpired =>
      validUntil != null && validUntil!.isBefore(DateTime.now()) && status == 'open';

  factory SupplierQuote.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return SupplierQuote(
      id: parseIntOrNull(map['id']),
      supplierId: parseIntOrNull(map['supplier_id']),
      supplierName: (map['supplier_name'] as String?) ?? '',
      productId: parseIntOrNull(map['product_id']),
      productName: (map['product_name'] as String?) ?? '',
      quantity: parseDouble(map['quantity']),
      unitPrice: parseDouble(map['unit_price']),
      validUntil: parseDate(map['valid_until']),
      notes: map['notes'] as String?,
      status: (map['status'] as String?) ?? 'open',
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        if (id != null) 'id': id,
        'supplier_id': supplierId,
        'supplier_name': supplierName,
        'product_id': productId,
        'product_name': productName,
        'quantity': quantity,
        'unit_price': unitPrice,
        'valid_until': isoOrNull(validUntil),
        'notes': notes,
        'status': status,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };

  SupplierQuote copyWith({
    String? supplierName,
    String? productName,
    double? quantity,
    double? unitPrice,
    DateTime? validUntil,
    String? notes,
    String? status,
    DateTime? updatedAt,
  }) {
    return SupplierQuote(
      id: id,
      supplierId: supplierId,
      supplierName: supplierName ?? this.supplierName,
      productId: productId,
      productName: productName ?? this.productName,
      quantity: quantity ?? this.quantity,
      unitPrice: unitPrice ?? this.unitPrice,
      validUntil: validUntil ?? this.validUntil,
      notes: notes ?? this.notes,
      status: status ?? this.status,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// مرتجع بضاعة لمورد.
class SupplierReturn {
  const SupplierReturn({
    this.id,
    this.supplierId,
    required this.supplierName,
    this.productId,
    required this.productName,
    this.quantity = 0,
    this.unitCost = 0,
    this.reason,
    this.status = 'pending',
    required this.createdAt,
    required this.updatedAt,
  });

  final int? id;
  final int? supplierId;
  final String supplierName;
  final int? productId;
  final String productName;
  final double quantity;
  final double unitCost;
  final String? reason;

  /// pending | returned | credited | cancelled
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;

  double get total => quantity * unitCost;

  factory SupplierReturn.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return SupplierReturn(
      id: parseIntOrNull(map['id']),
      supplierId: parseIntOrNull(map['supplier_id']),
      supplierName: (map['supplier_name'] as String?) ?? '',
      productId: parseIntOrNull(map['product_id']),
      productName: (map['product_name'] as String?) ?? '',
      quantity: parseDouble(map['quantity']),
      unitCost: parseDouble(map['unit_cost']),
      reason: map['reason'] as String?,
      status: (map['status'] as String?) ?? 'pending',
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        if (id != null) 'id': id,
        'supplier_id': supplierId,
        'supplier_name': supplierName,
        'product_id': productId,
        'product_name': productName,
        'quantity': quantity,
        'unit_cost': unitCost,
        'reason': reason,
        'status': status,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };

  SupplierReturn copyWith({
    String? status,
    String? reason,
    double? quantity,
    double? unitCost,
    DateTime? updatedAt,
  }) {
    return SupplierReturn(
      id: id,
      supplierId: supplierId,
      supplierName: supplierName,
      productId: productId,
      productName: productName,
      quantity: quantity ?? this.quantity,
      unitCost: unitCost ?? this.unitCost,
      reason: reason ?? this.reason,
      status: status ?? this.status,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
