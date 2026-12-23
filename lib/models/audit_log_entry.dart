import '../utils/type_parsers.dart';

/// سطر في سجل التدقيق (من أنشأ/عدّل/حذف وماذا حدث).
class AuditLogEntry {
  const AuditLogEntry({
    this.id,
    required this.entity,
    this.entityId,
    required this.action,
    this.summary,
    required this.createdAt,
  });

  final int? id;
  final String entity;
  final String? entityId;
  final String action;
  final String? summary;
  final DateTime createdAt;

  factory AuditLogEntry.fromMap(Map<String, dynamic> map) {
    return AuditLogEntry(
      id: parseIntOrNull(map['id']),
      entity: (map['entity'] as String?) ?? '',
      entityId: map['entity_id']?.toString(),
      action: (map['action'] as String?) ?? '',
      summary: map['summary'] as String?,
      createdAt: parseDate(map['created_at']) ?? DateTime.now(),
    );
  }
}
