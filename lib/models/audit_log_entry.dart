import '../utils/type_parsers.dart';

/// سطر في سجل التدقيق (من أنشأ/عدّل/حذف وماذا حدث).
class AuditLogEntry {
  const AuditLogEntry({
    this.id,
    required this.entity,
    this.entityId,
    required this.action,
    this.summary,
    this.userId,
    this.userName,
    required this.createdAt,
  });

  final int? id;
  final String entity;
  final String? entityId;
  final String action;
  final String? summary;

  /// الفاعل اللي عمل العملية (من المشغلات).
  final int? userId;
  final String? userName;
  final DateTime createdAt;

  factory AuditLogEntry.fromMap(Map<String, dynamic> map) {
    return AuditLogEntry(
      id: parseIntOrNull(map['id']),
      entity: (map['entity'] as String?) ?? '',
      entityId: map['entity_id']?.toString(),
      action: (map['action'] as String?) ?? '',
      summary: map['summary'] as String?,
      userId: parseIntOrNull(map['user_id']),
      userName: map['user_name'] as String?,
      createdAt: parseDate(map['created_at']) ?? DateTime.now(),
    );
  }
}

/// ملخص حركة مستخدم واحد: عدد العمليات وأنواعها وآخر وقت.
class UserActivitySummary {
  const UserActivitySummary({
    this.userId,
    required this.userName,
    required this.total,
    required this.inserts,
    required this.updates,
    required this.deletes,
    this.lastAt,
  });

  final int? userId;
  final String userName;
  final int total;
  final int inserts;
  final int updates;
  final int deletes;
  final DateTime? lastAt;

  bool get hasName => userName.trim().isNotEmpty;
}
