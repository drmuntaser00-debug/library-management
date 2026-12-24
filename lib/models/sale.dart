import '../utils/type_parsers.dart';

class Sale {
  const Sale({
    this.id,
    required this.invoiceNumber,
    this.subscriberId,
    this.customerName,
    this.subtotal = 0,
    this.discount = 0,
    this.taxAmount = 0,
    this.totalAmount = 0,
    this.paidAmount = 0,
    this.remainingAmount = 0,
    this.paymentMethod = 'cash',
    this.status = 'completed',
    this.tableId,
    this.orderType = 'dine_in',
    this.orderStatus = 'completed',
    this.notes,
    required this.saleDate,
    this.branchId,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final int? id;
  final String invoiceNumber;
  final int? subscriberId;
  final String? customerName;
  final double subtotal;
  final double discount;
  final double taxAmount;
  final double totalAmount;
  final double paidAmount;
  final double remainingAmount;
  final String paymentMethod;
  final String status;

  /// طاولة الطلب (للمطاعم) إن وُجدت.
  final int? tableId;

  /// نوع الطلب: dine_in / takeaway / delivery.
  final String orderType;

  /// حالة الطلب: pending / preparing / ready / completed / cancelled.
  final String orderStatus;
  final String? notes;
  final DateTime saleDate;

  /// الفرع الذي تمت فيه الفاتورة (إن وُجد).
  final int? branchId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  String get paymentMethodLabel {
    switch (paymentMethod) {
      case 'card':
        return 'بطاقة';
      case 'credit':
        return 'آجل';
      default:
        return 'نقدي';
    }
  }

  factory Sale.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return Sale(
      id: parseIntOrNull(map['id']),
      invoiceNumber: (map['invoice_number'] as String?) ?? '',
      subscriberId: parseIntOrNull(map['subscriber_id']),
      customerName: map['customer_name'] as String?,
      subtotal: parseDouble(map['subtotal']),
      discount: parseDouble(map['discount']),
      taxAmount: parseDouble(map['tax_amount']),
      totalAmount: parseDouble(map['total_amount']),
      paidAmount: parseDouble(map['paid_amount']),
      remainingAmount: parseDouble(map['remaining_amount']),
      paymentMethod: (map['payment_method'] as String?) ?? 'cash',
      status: (map['status'] as String?) ?? 'completed',
      tableId: parseIntOrNull(map['table_id']),
      orderType: (map['order_type'] as String?) ?? 'dine_in',
      orderStatus: (map['order_status'] as String?) ?? 'completed',
      notes: map['notes'] as String?,
      saleDate: parseDate(map['sale_date']) ?? createdAt,
      branchId: parseIntOrNull(map['branch_id']),
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
      deletedAt: parseDate(map['deleted_at']),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        if (id != null) 'id': id,
        'invoice_number': invoiceNumber,
        'subscriber_id': subscriberId,
        'customer_name': customerName,
        'subtotal': subtotal,
        'discount': discount,
        'tax_amount': taxAmount,
        'total_amount': totalAmount,
        'paid_amount': paidAmount,
        'remaining_amount': remainingAmount,
        'payment_method': paymentMethod,
        'status': status,
        'table_id': tableId,
        'order_type': orderType,
        'order_status': orderStatus,
        'notes': notes,
        'sale_date': saleDate.toIso8601String(),
        'branch_id': branchId,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
        'deleted_at': isoOrNull(deletedAt),
      };

  Sale copyWith({String? orderStatus, DateTime? updatedAt}) {
    return Sale(
      id: id,
      invoiceNumber: invoiceNumber,
      subscriberId: subscriberId,
      customerName: customerName,
      subtotal: subtotal,
      discount: discount,
      taxAmount: taxAmount,
      totalAmount: totalAmount,
      paidAmount: paidAmount,
      remainingAmount: remainingAmount,
      paymentMethod: paymentMethod,
      status: status,
      tableId: tableId,
      orderType: orderType,
      orderStatus: orderStatus ?? this.orderStatus,
      notes: notes,
      saleDate: saleDate,
      branchId: branchId,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt,
    );
  }
}

class SaleItem {
  const SaleItem({
    this.id,
    required this.saleId,
    this.productId,
    required this.productName,
    required this.quantity,
    required this.unitPrice,
    required this.total,
    required this.createdAt,
  });

  final int? id;
  final int saleId;
  final int? productId;
  final String productName;
  final double quantity;
  final double unitPrice;
  final double total;
  final DateTime createdAt;

  factory SaleItem.fromMap(Map<String, dynamic> map) {
    return SaleItem(
      id: parseIntOrNull(map['id']),
      saleId: parseInteger(map['sale_id']),
      productId: parseIntOrNull(map['product_id']),
      productName: (map['product_name'] as String?) ?? '',
      quantity: parseDouble(map['quantity']),
      unitPrice: parseDouble(map['unit_price']),
      total: parseDouble(map['total']),
      createdAt: parseDate(map['created_at']) ?? DateTime.now(),
    );
  }
}

/// عنصر سلة قبل حفظ الفاتورة.
class SaleItemDraft {
  const SaleItemDraft({
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.unitPrice,
  });

  final int productId;
  final String productName;
  final double quantity;
  final double unitPrice;

  double get total => quantity * unitPrice;
}
