import '../utils/type_parsers.dart';

/// مجموعة عملاء/وسم تسويقي.
class CustomerGroup {
  const CustomerGroup({
    this.id,
    required this.name,
    this.color,
    this.discountPercent = 0,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final int? id;
  final String name;
  final String? color;
  final double discountPercent;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  factory CustomerGroup.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return CustomerGroup(
      id: parseIntOrNull(map['id']),
      name: (map['name'] as String?) ?? '',
      color: map['color'] as String?,
      discountPercent: parseDouble(map['discount_percent']),
      notes: map['notes'] as String?,
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
      deletedAt: parseDate(map['deleted_at']),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        if (id != null) 'id': id,
        'name': name,
        'color': color,
        'discount_percent': discountPercent,
        'notes': notes,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
        'deleted_at': isoOrNull(deletedAt),
      };

  CustomerGroup copyWith({
    String? name,
    String? color,
    double? discountPercent,
    String? notes,
    DateTime? updatedAt,
  }) {
    return CustomerGroup(
      id: id,
      name: name ?? this.name,
      color: color ?? this.color,
      discountPercent: discountPercent ?? this.discountPercent,
      notes: notes ?? this.notes,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt,
    );
  }
}

/// جهة اتصال مختصرة لاستخدامها في الحملات والمجموعات.
class CustomerContact {
  const CustomerContact({required this.id, required this.name, this.phone});

  final int id;
  final String name;
  final String? phone;
}

/// رسالة حملة تسويقية لمجموعة عملاء.
class CampaignMessage {
  const CampaignMessage({
    this.id,
    required this.name,
    this.groupId,
    this.message = '',
    this.channel = 'whatsapp',
    this.status = 'draft',
    required this.createdAt,
    required this.updatedAt,
  });

  final int? id;
  final String name;
  final int? groupId;
  final String message;

  /// whatsapp | sms | print
  final String channel;
  /// draft | sent
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory CampaignMessage.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return CampaignMessage(
      id: parseIntOrNull(map['id']),
      name: (map['name'] as String?) ?? '',
      groupId: parseIntOrNull(map['group_id']),
      message: (map['message'] as String?) ?? '',
      channel: (map['channel'] as String?) ?? 'whatsapp',
      status: (map['status'] as String?) ?? 'draft',
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        if (id != null) 'id': id,
        'name': name,
        'group_id': groupId,
        'message': message,
        'channel': channel,
        'status': status,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };

  CampaignMessage copyWith({
    String? name,
    int? groupId,
    String? message,
    String? channel,
    String? status,
    DateTime? updatedAt,
  }) {
    return CampaignMessage(
      id: id,
      name: name ?? this.name,
      groupId: groupId ?? this.groupId,
      message: message ?? this.message,
      channel: channel ?? this.channel,
      status: status ?? this.status,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
