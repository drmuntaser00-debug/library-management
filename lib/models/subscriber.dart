import '../utils/type_parsers.dart';
import '../l10n/ui_strings.dart';

class Subscriber {
  const Subscriber({
    this.id,
    required this.name,
    this.phone,
    this.notes,
    this.status = 'active',
    this.planId,
    this.subscriptionType,
    this.subscriptionAmount = 0,
    required this.registrationDate,
    this.endDate,
    this.debts = 0,
    this.loyaltyPoints = 0,
    this.lastPaymentDate,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final int? id;
  final String name;
  final String? phone;
  final String? notes;
  final String status;
  final int? planId;
  final String? subscriptionType;
  final double subscriptionAmount;
  final DateTime registrationDate;
  final DateTime? endDate;
  final double debts;
  final double loyaltyPoints;
  final DateTime? lastPaymentDate;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  String get statusLabel {
    switch (status) {
      case 'active':
        return tr('sub_active');
      case 'expired':
        return tr('sub_expired');
      case 'pending':
        return tr('sub_pending');
      default:
        return status;
    }
  }

  factory Subscriber.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return Subscriber(
      id: parseIntOrNull(map['id']),
      name: (map['name'] as String?) ?? '',
      phone: map['phone'] as String?,
      notes: map['notes'] as String?,
      status: (map['status'] as String?) ?? 'active',
      planId: parseIntOrNull(map['plan_id']),
      subscriptionType: map['subscription_type'] as String?,
      subscriptionAmount: parseDouble(map['subscription_amount']),
      registrationDate: parseDate(map['registration_date']) ?? createdAt,
      endDate: parseDate(map['end_date']),
      debts: parseDouble(map['debts']),
      loyaltyPoints: parseDouble(map['loyalty_points']),
      lastPaymentDate: parseDate(map['last_payment_date']),
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
      deletedAt: parseDate(map['deleted_at']),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        if (id != null) 'id': id,
        'name': name,
        'phone': phone,
        'notes': notes,
        'status': status,
        'plan_id': planId,
        'subscription_type': subscriptionType,
        'subscription_amount': subscriptionAmount,
        'registration_date': registrationDate.toIso8601String(),
        'end_date': isoOrNull(endDate),
        'debts': debts,
        'loyalty_points': loyaltyPoints,
        'last_payment_date': isoOrNull(lastPaymentDate),
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
        'deleted_at': isoOrNull(deletedAt),
      };

  Subscriber copyWith({
    String? name,
    String? phone,
    String? notes,
    String? status,
    int? planId,
    String? subscriptionType,
    double? subscriptionAmount,
    DateTime? endDate,
    double? debts,
    double? loyaltyPoints,
    DateTime? lastPaymentDate,
    DateTime? updatedAt,
  }) {
    return Subscriber(
      id: id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      notes: notes ?? this.notes,
      status: status ?? this.status,
      planId: planId ?? this.planId,
      subscriptionType: subscriptionType ?? this.subscriptionType,
      subscriptionAmount: subscriptionAmount ?? this.subscriptionAmount,
      registrationDate: registrationDate,
      endDate: endDate ?? this.endDate,
      debts: debts ?? this.debts,
      loyaltyPoints: loyaltyPoints ?? this.loyaltyPoints,
      lastPaymentDate: lastPaymentDate ?? this.lastPaymentDate,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt,
    );
  }
}

/// سجل اشتراك (أساسي أو تجديد) لمشترك.
class SubscriptionRecord {
  const SubscriptionRecord({
    this.id,
    required this.subscriberId,
    this.planId,
    this.type,
    required this.amount,
    required this.startDate,
    required this.endDate,
    this.isPaid = true,
    this.notes,
    required this.createdAt,
  });

  final int? id;
  final int subscriberId;
  final int? planId;
  final String? type;
  final double amount;
  final DateTime startDate;
  final DateTime endDate;
  final bool isPaid;
  final String? notes;
  final DateTime createdAt;

  factory SubscriptionRecord.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return SubscriptionRecord(
      id: parseIntOrNull(map['id']),
      subscriberId: parseInteger(map['subscriber_id']),
      planId: parseIntOrNull(map['plan_id']),
      type: map['type'] as String?,
      amount: parseDouble(map['amount']),
      startDate: parseDate(map['start_date']) ?? createdAt,
      endDate: parseDate(map['end_date']) ?? createdAt,
      isPaid: parseBool(map['is_paid']),
      notes: map['notes'] as String?,
      createdAt: createdAt,
    );
  }
}
