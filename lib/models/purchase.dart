import '../utils/type_parsers.dart';

/// فاتورة مشتريات من مورّد.
class PurchaseOrder {
  const PurchaseOrder({
    this.id,
    required this.supplierId,
    this.supplierName,
    required this.invoiceNo,
    required this.purchaseDate,
    this.totalAmount = 0,
    this.paidAmount = 0,
    this.notes,
    this.branchId,
    this.status = 'received',
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final int? id;
  final int? supplierId;
  final String? supplierName;
  final String invoiceNo;
  final DateTime purchaseDate;
  final double totalAmount;
  final double paidAmount;
  final String? notes;
  final int? branchId;
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  double get remainingAmount => totalAmount - paidAmount;

  factory PurchaseOrder.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return PurchaseOrder(
      id: parseIntOrNull(map['id']),
      supplierId: parseIntOrNull(map['supplier_id']),
      supplierName: map['supplier_name'] as String?,
      invoiceNo: (map['invoice_no'] as String?) ?? '',
      purchaseDate: parseDate(map['purchase_date']) ?? createdAt,
      totalAmount: parseDouble(map['total_amount']),
      paidAmount: parseDouble(map['paid_amount']),
      notes: map['notes'] as String?,
      branchId: parseIntOrNull(map['branch_id']),
      status: (map['status'] as String?) ?? 'received',
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
      deletedAt: parseDate(map['deleted_at']),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        if (id != null) 'id': id,
        'supplier_id': supplierId,
        'invoice_no': invoiceNo,
        'purchase_date': purchaseDate.toIso8601String(),
        'total_amount': totalAmount,
        'paid_amount': paidAmount,
        'notes': notes,
        'branch_id': branchId,
        'status': status,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
        'deleted_at': isoOrNull(deletedAt),
      };
}

/// بند داخل فاتورة مشتريات.
class PurchaseItem {
  const PurchaseItem({
    this.id,
    required this.purchaseId,
    this.productId,
    required this.productName,
    required this.quantity,
    required this.unitCost,
    required this.total,
    required this.createdAt,
  });

  final int? id;
  final int purchaseId;
  final int? productId;
  final String productName;
  final double quantity;
  final double unitCost;
  final double total;
  final DateTime createdAt;

  factory PurchaseItem.fromMap(Map<String, dynamic> map) {
    return PurchaseItem(
      id: parseIntOrNull(map['id']),
      purchaseId: parseInteger(map['purchase_id']),
      productId: parseIntOrNull(map['product_id']),
      productName: (map['product_name'] as String?) ?? '',
      quantity: parseDouble(map['quantity']),
      unitCost: parseDouble(map['unit_cost']),
      total: parseDouble(map['total']),
      createdAt: parseDate(map['created_at']) ?? DateTime.now(),
    );
  }
}

/// مدخل بند جديد عند إنشاء فاتورة مشتريات.
class PurchaseItemDraft {
  const PurchaseItemDraft({
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.unitCost,
  });

  final int productId;
  final String productName;
  final double quantity;
  final double unitCost;

  double get total => quantity * unitCost;
}
