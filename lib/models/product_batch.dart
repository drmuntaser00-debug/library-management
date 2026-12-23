import '../utils/type_parsers.dart';

/// دفعة مخزون لصنف (لصيدلية: رقم التشغيلة وتاريخ الصلاحية).
class ProductBatch {
  const ProductBatch({
    this.id,
    required this.productId,
    this.branchId,
    this.batchNo,
    this.expiryDate,
    this.quantity = 0,
    this.productName,
    required this.createdAt,
    required this.updatedAt,
  });

  final int? id;
  final int productId;
  final int? branchId;
  final String? batchNo;
  final DateTime? expiryDate;
  final double quantity;

  /// اسم الصنف (يأتي من الربط مع products في الاستعلامات).
  final String? productName;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isExpired {
    final date = expiryDate;
    if (date == null) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final end = DateTime(date.year, date.month, date.day);
    return end.isBefore(today);
  }

  int? get daysUntilExpiry {
    final date = expiryDate;
    if (date == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final end = DateTime(date.year, date.month, date.day);
    return end.difference(today).inDays;
  }

  factory ProductBatch.fromMap(Map<String, dynamic> map, {String? productName}) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return ProductBatch(
      id: parseIntOrNull(map['id']),
      productId: parseInteger(map['product_id']),
      branchId: parseIntOrNull(map['branch_id']),
      batchNo: map['batch_no'] as String?,
      expiryDate: parseDate(map['expiry_date']),
      quantity: parseDouble(map['quantity']),
      productName: productName,
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        if (id != null) 'id': id,
        'product_id': productId,
        'branch_id': branchId,
        'batch_no': batchNo,
        'expiry_date': isoOrNull(expiryDate),
        'quantity': quantity,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };

  ProductBatch copyWith({
    String? batchNo,
    DateTime? expiryDate,
    double? quantity,
    int? branchId,
    String? productName,
    DateTime? updatedAt,
  }) {
    return ProductBatch(
      id: id,
      productId: productId,
      branchId: branchId ?? this.branchId,
      batchNo: batchNo ?? this.batchNo,
      expiryDate: expiryDate ?? this.expiryDate,
      quantity: quantity ?? this.quantity,
      productName: productName ?? this.productName,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
