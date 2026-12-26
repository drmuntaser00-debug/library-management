import '../services/analytics/cart_pricing.dart';
import '../services/analytics/money_math.dart';
import '../utils/type_parsers.dart';
import '../l10n/ui_strings.dart';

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
    this.tenderedAmount = 0,
    this.changeAmount = 0,
    this.idempotencyKey,
    this.paymentMethod = 'cash',
    this.status = 'completed',
    this.tableId,
    this.orderType = 'dine_in',
    this.orderStatus = 'completed',
    this.notes,
    required this.saleDate,
    this.branchId,
    this.userId,
    this.userName,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.deliveryAddress,
    this.deliveryPhone,
    this.deliveryDriver,
    this.deliveryFee = 0,
  });

  final int? id;
  final String invoiceNumber;

  /// طلب التوصيل: العنوان والتليفون والمندوب ورسوم التوصيل.
  final String? deliveryAddress;
  final String? deliveryPhone;
  final String? deliveryDriver;
  final double deliveryFee;
  final int? subscriberId;
  final String? customerName;
  final double subtotal;
  final double discount;
  final double taxAmount;
  final double totalAmount;
  final double paidAmount;
  final double remainingAmount;

  /// المبلغ النقدي/المدفوع المستلم من العميل قبل خصم الفكة (للنقد: ما دفعه فعلاً).
  final double tenderedAmount;

  /// الفكة المستحقة للعميل (المستلم − الإجمالي، لا تقل عن صفر).
  final double changeAmount;

  /// مفتاح منع تكرار البيع لنفس المسودة (لا يُسجَّل البيع مرتين عند إعادة الإرسال).
  final String? idempotencyKey;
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

  /// الكاشير/المستخدم اللي عمل الفاتورة.
  final int? userId;
  final String? userName;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  String get paymentMethodLabel {
    switch (paymentMethod) {
      case 'card':
        return tr('pay_card');
      case 'credit':
        return tr('pay_credit');
      default:
        return tr('pay_cash');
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
      tenderedAmount: parseDouble(map['tendered_amount']),
      changeAmount: parseDouble(map['change_amount']),
      idempotencyKey: map['idempotency_key'] as String?,
      paymentMethod: (map['payment_method'] as String?) ?? 'cash',
      status: (map['status'] as String?) ?? 'completed',
      tableId: parseIntOrNull(map['table_id']),
      orderType: (map['order_type'] as String?) ?? 'dine_in',
      orderStatus: (map['order_status'] as String?) ?? 'completed',
      notes: map['notes'] as String?,
      saleDate: parseDate(map['sale_date']) ?? createdAt,
      branchId: parseIntOrNull(map['branch_id']),
      userId: parseIntOrNull(map['user_id']),
      userName: map['user_name'] as String?,
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
      deletedAt: parseDate(map['deleted_at']),
      deliveryAddress: map['delivery_address'] as String?,
      deliveryPhone: map['delivery_phone'] as String?,
      deliveryDriver: map['delivery_driver'] as String?,
      deliveryFee: parseDouble(map['delivery_fee']),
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
        'tendered_amount': tenderedAmount,
        'change_amount': changeAmount,
        'idempotency_key': idempotencyKey,
        'payment_method': paymentMethod,
        'status': status,
        'table_id': tableId,
        'order_type': orderType,
        'order_status': orderStatus,
        'notes': notes,
        'sale_date': saleDate.toIso8601String(),
        'branch_id': branchId,
        'user_id': userId,
        'user_name': userName,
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
      tenderedAmount: tenderedAmount,
      changeAmount: changeAmount,
      idempotencyKey: idempotencyKey,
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
    this.discount = 0,
    this.discountPercent = 0,
    required this.createdAt,
    this.kitchenStatus,
    this.kitchenStation,
    this.note,
  });

  final int? id;
  final int saleId;

  /// حالة البند في المطبخ: new | preparing | ready (null = مش للمطبخ).
  final String? kitchenStatus;

  /// محطة التحضير (مشويات، مشروبات...).
  final String? kitchenStation;

  /// ملاحظة البند للمطبخ.
  final String? note;
  final int? productId;
  final String productName;
  final double quantity;
  final double unitPrice;

  /// صافي البند بعد خصم البند.
  final double total;

  /// قيمة خصم البند (مبلغ).
  final double discount;

  /// نسبة خصم البند (0..100) كما أُدخلت في نقطة البيع.
  final double discountPercent;
  final DateTime createdAt;

  /// إجمالي البند قبل خصمه.
  double get grossTotal => unitPrice * quantity;

  factory SaleItem.fromMap(Map<String, dynamic> map) {
    return SaleItem(
      id: parseIntOrNull(map['id']),
      saleId: parseInteger(map['sale_id']),
      productId: parseIntOrNull(map['product_id']),
      productName: (map['product_name'] as String?) ?? '',
      quantity: parseDouble(map['quantity']),
      unitPrice: parseDouble(map['unit_price']),
      total: parseDouble(map['total']),
      discount: parseDouble(map['discount']),
      discountPercent: parseDouble(map['discount_percent']),
      createdAt: parseDate(map['created_at']) ?? DateTime.now(),
      kitchenStatus: map['kitchen_status'] as String?,
      kitchenStation: map['kitchen_station'] as String?,
      note: map['item_note'] as String?,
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
    this.percentDiscount = 0,
    this.amountDiscount = 0,
    this.taxExempt = false,
    this.isService = false,
    this.note,
  });

  /// بند خدمة بدون صنف في المخزون (موعد، أجر عمالة، ليلة غرفة...).
  /// [productId] بيتجاهل، والبند بيتسجّل بدون خصم مخزون.
  const SaleItemDraft.service({
    required this.productName,
    required this.quantity,
    required this.unitPrice,
    this.percentDiscount = 0,
    this.amountDiscount = 0,
    this.taxExempt = false,
    this.note,
  })  : productId = 0,
        isService = true;

  final int productId;
  final String productName;
  final bool isService;

  /// ملاحظة البند للمطبخ (بدون بصل، زيادة صوص...).
  final String? note;

  /// وحدات الأصناف اللي بتتباع كخدمة من غير مخزون.
  static const Set<String> serviceUnits = <String>{'خدمة', 'service', 'اشتراك', 'membership'};

  /// الوحدة الافتراضية للخدمة والقطعة.
  static const String serviceUnit = 'خدمة';
  static const String pieceUnit = 'قطعة';
  final double quantity;
  final double unitPrice;

  /// نسبة خصم البند (0..100).
  final double percentDiscount;

  /// مبلغ خصم البند الثابت.
  final double amountDiscount;

  /// هل البند معفى من الضريبة؟
  final bool taxExempt;

  /// إجمالي البند قبل خصمه.
  double get gross => quantity * unitPrice;

  /// قيمة خصم البند.
  double get discount => lineDiscountAmount(
        quantity: quantity,
        unitPrice: unitPrice,
        percent: percentDiscount,
        amount: amountDiscount,
      );

  /// صافي البند بعد خصمه (هو ما يدخل في إجماليات الفاتورة).
  double get total => round2(gross - discount);
}
