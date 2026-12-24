import '../utils/type_parsers.dart';

/// تذكير مخصص ينشئه المستخدم: عنوان ووقت وتكرار اختياري.
class CustomReminder {
  const CustomReminder({
    this.id,
    required this.title,
    this.body,
    required this.remindAt,
    this.repeat = 'none',
    this.enabled = true,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final int? id;
  final String title;
  final String? body;
  final DateTime remindAt;

  /// none | daily | weekly | monthly
  final String repeat;
  final bool enabled;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  factory CustomReminder.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return CustomReminder(
      id: parseIntOrNull(map['id']),
      title: (map['title'] as String?) ?? '',
      body: map['body'] as String?,
      remindAt: parseDate(map['remind_at']) ?? createdAt,
      repeat: (map['repeat_rule'] as String?) ?? 'none',
      enabled: parseBool(map['enabled']),
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
      deletedAt: parseDate(map['deleted_at']),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        if (id != null) 'id': id,
        'title': title,
        'body': body,
        'remind_at': remindAt.toIso8601String(),
        'repeat_rule': repeat,
        'enabled': boolToInt(enabled),
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
        'deleted_at': isoOrNull(deletedAt),
      };

  CustomReminder copyWith({
    String? title,
    String? body,
    DateTime? remindAt,
    String? repeat,
    bool? enabled,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) {
    return CustomReminder(
      id: id,
      title: title ?? this.title,
      body: body ?? this.body,
      remindAt: remindAt ?? this.remindAt,
      repeat: repeat ?? this.repeat,
      enabled: enabled ?? this.enabled,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }
}
