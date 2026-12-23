import '../utils/type_parsers.dart';

/// أي حركة مالية مرتبطة بمشترك أو فاتورة.
class Payment {
  const Payment({
    this.id,
    this.subscriberId,
    this.saleId,
    required this.type,
    required this.amount,
    this.paymentMethod,
    this.previousDebt = 0,
    this.newDebt = 0,
    this.notes,
    required this.paidAt,
    required this.createdAt,
  });

  final int? id;
  final int? subscriberId;
  final int? saleId;
  final String type;
  final double amount;
  final String? paymentMethod;
  final double previousDebt;
  final double newDebt;
  final String? notes;
  final DateTime paidAt;
  final DateTime createdAt;

  String get typeLabel {
    switch (type) {
      case 'debt_payment':
        return 'دفع دين';
      case 'debt_charge':
        return 'إضافة دين';
      case 'subscription':
        return 'اشتراك';
      case 'sale':
        return 'بيع';
      case 'clear':
        return 'مسح دين';
      case 'adjustment':
        return 'تسوية';
      default:
        return type;
    }
  }

  factory Payment.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return Payment(
      id: parseIntOrNull(map['id']),
      subscriberId: parseIntOrNull(map['subscriber_id']),
      saleId: parseIntOrNull(map['sale_id']),
      type: (map['type'] as String?) ?? '',
      amount: parseDouble(map['amount']),
      paymentMethod: map['payment_method'] as String?,
      previousDebt: parseDouble(map['previous_debt']),
      newDebt: parseDouble(map['new_debt']),
      notes: map['notes'] as String?,
      paidAt: parseDate(map['paid_at']) ?? createdAt,
      createdAt: createdAt,
    );
  }
}

/// قيد في دفتر الديون (إضافة دين أو دفعة).
class DebtEntry {
  const DebtEntry({
    this.id,
    required this.subscriberId,
    this.saleId,
    required this.type,
    required this.amount,
    required this.balanceAfter,
    this.notes,
    required this.createdAt,
  });

  final int? id;
  final int subscriberId;
  final int? saleId;
  final String type;
  final double amount;
  final double balanceAfter;
  final String? notes;
  final DateTime createdAt;

  String get typeLabel {
    switch (type) {
      case 'charge':
        return 'إضافة دين';
      case 'payment':
        return 'دفعة';
      case 'clear':
        return 'مسح دين';
      case 'adjustment':
        return 'تسوية';
      default:
        return type;
    }
  }

  factory DebtEntry.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return DebtEntry(
      id: parseIntOrNull(map['id']),
      subscriberId: parseInteger(map['subscriber_id']),
      saleId: parseIntOrNull(map['sale_id']),
      type: (map['type'] as String?) ?? '',
      amount: parseDouble(map['amount']),
      balanceAfter: parseDouble(map['balance_after']),
      notes: map['notes'] as String?,
      createdAt: createdAt,
    );
  }
}
