import '../utils/type_parsers.dart';

/// شيك آجل (وارد من عميل أو صادر لمورد).
class PostdatedCheque {
  const PostdatedCheque({
    this.id,
    this.direction = 'in',
    required this.partyName,
    this.subscriberId,
    this.amount = 0,
    required this.dueDate,
    this.chequeNumber,
    this.bankName,
    this.status = 'pending',
    this.notes,
    this.branchId,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final int? id;

  /// 'in' شيك وارد (من عميل) و 'out' شيك صادر (لمورد).
  final String direction;
  final String partyName;
  final int? subscriberId;
  final double amount;
  final DateTime dueDate;
  final String? chequeNumber;
  final String? bankName;

  /// pending | cleared | bounced | cancelled
  final String status;
  final String? notes;
  final int? branchId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isIncoming => direction == 'in';
  bool get isClosed => status != 'pending';
  bool get isOverdue =>
      status == 'pending' && dueDate.isBefore(DateTime.now());
  bool get isDueSoon {
    if (status != 'pending') return false;
    final days = dueDate.difference(DateTime.now()).inDays;
    return days >= 0 && days <= 7;
  }

  int get daysLeft => dueDate.difference(DateTime.now()).inDays;

  factory PostdatedCheque.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return PostdatedCheque(
      id: parseIntOrNull(map['id']),
      direction: (map['direction'] as String?) ?? 'in',
      partyName: (map['party_name'] as String?) ?? '',
      subscriberId: parseIntOrNull(map['subscriber_id']),
      amount: parseDouble(map['amount']),
      dueDate: parseDate(map['due_date']) ?? createdAt,
      chequeNumber: map['cheque_number'] as String?,
      bankName: map['bank_name'] as String?,
      status: (map['status'] as String?) ?? 'pending',
      notes: map['notes'] as String?,
      branchId: parseIntOrNull(map['branch_id']),
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
      deletedAt: parseDate(map['deleted_at']),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        if (id != null) 'id': id,
        'direction': direction,
        'party_name': partyName,
        'subscriber_id': subscriberId,
        'amount': amount,
        'due_date': dueDate.toIso8601String(),
        'cheque_number': chequeNumber,
        'bank_name': bankName,
        'status': status,
        'notes': notes,
        'branch_id': branchId,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
        'deleted_at': isoOrNull(deletedAt),
      };

  PostdatedCheque copyWith({
    String? direction,
    String? partyName,
    int? subscriberId,
    double? amount,
    DateTime? dueDate,
    String? chequeNumber,
    String? bankName,
    String? status,
    String? notes,
    int? branchId,
    DateTime? updatedAt,
  }) {
    return PostdatedCheque(
      id: id,
      direction: direction ?? this.direction,
      partyName: partyName ?? this.partyName,
      subscriberId: subscriberId ?? this.subscriberId,
      amount: amount ?? this.amount,
      dueDate: dueDate ?? this.dueDate,
      chequeNumber: chequeNumber ?? this.chequeNumber,
      bankName: bankName ?? this.bankName,
      status: status ?? this.status,
      notes: notes ?? this.notes,
      branchId: branchId ?? this.branchId,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt,
    );
  }
}

/// قسط مستحق على عميل.
class CustomerInstallment {
  const CustomerInstallment({
    this.id,
    this.subscriberId,
    required this.customerName,
    required this.title,
    this.amount = 0,
    this.paidAmount = 0,
    required this.dueDate,
    this.status = 'pending',
    this.notes,
    this.branchId,
    required this.createdAt,
    required this.updatedAt,
  });

  final int? id;
  final int? subscriberId;
  final String customerName;
  final String title;
  final double amount;
  final double paidAmount;
  final DateTime dueDate;

  /// pending | partial | paid | cancelled
  final String status;
  final String? notes;
  final int? branchId;
  final DateTime createdAt;
  final DateTime updatedAt;

  double get remaining {
    final value = amount - paidAmount;
    return value <= 0 ? 0 : value;
  }

  bool get isPaid => paidAmount >= amount && amount > 0;
  bool get isOverdue => status != 'paid' && status != 'cancelled' && dueDate.isBefore(DateTime.now());
  int get daysLeft => dueDate.difference(DateTime.now()).inDays;

  String get computedStatus {
    if (status == 'cancelled') return 'cancelled';
    if (isPaid) return 'paid';
    if (paidAmount > 0) return 'partial';
    return 'pending';
  }

  factory CustomerInstallment.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return CustomerInstallment(
      id: parseIntOrNull(map['id']),
      subscriberId: parseIntOrNull(map['subscriber_id']),
      customerName: (map['customer_name'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      amount: parseDouble(map['amount']),
      paidAmount: parseDouble(map['paid_amount']),
      dueDate: parseDate(map['due_date']) ?? createdAt,
      status: (map['status'] as String?) ?? 'pending',
      notes: map['notes'] as String?,
      branchId: parseIntOrNull(map['branch_id']),
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        if (id != null) 'id': id,
        'subscriber_id': subscriberId,
        'customer_name': customerName,
        'title': title,
        'amount': amount,
        'paid_amount': paidAmount,
        'due_date': dueDate.toIso8601String(),
        'status': status,
        'notes': notes,
        'branch_id': branchId,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };

  CustomerInstallment copyWith({
    int? subscriberId,
    String? customerName,
    String? title,
    double? amount,
    double? paidAmount,
    DateTime? dueDate,
    String? status,
    String? notes,
    int? branchId,
    DateTime? updatedAt,
  }) {
    return CustomerInstallment(
      id: id,
      subscriberId: subscriberId ?? this.subscriberId,
      customerName: customerName ?? this.customerName,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      paidAmount: paidAmount ?? this.paidAmount,
      dueDate: dueDate ?? this.dueDate,
      status: status ?? this.status,
      notes: notes ?? this.notes,
      branchId: branchId ?? this.branchId,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
