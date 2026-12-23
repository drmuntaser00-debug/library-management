import '../utils/type_parsers.dart';

/// حركة نقاط ولاء لمشترك (كسب/استبدال/تعديل يدوي).
class LoyaltyTransaction {
  const LoyaltyTransaction({
    this.id,
    required this.subscriberId,
    this.saleId,
    required this.type,
    required this.points,
    this.notes,
    required this.createdAt,
  });

  final int? id;
  final int subscriberId;
  final int? saleId;
  final String type;
  final double points;
  final String? notes;
  final DateTime createdAt;

  factory LoyaltyTransaction.fromMap(Map<String, dynamic> map) {
    return LoyaltyTransaction(
      id: parseIntOrNull(map['id']),
      subscriberId: parseInteger(map['subscriber_id']),
      saleId: parseIntOrNull(map['sale_id']),
      type: (map['type'] as String?) ?? 'earn',
      points: parseDouble(map['points']),
      notes: map['notes'] as String?,
      createdAt: parseDate(map['created_at']) ?? DateTime.now(),
    );
  }
}
