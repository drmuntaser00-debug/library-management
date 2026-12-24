import 'package:sqflite/sqflite.dart';

import '../../models/custom_reminder.dart';
import '../../utils/type_parsers.dart';
import '../database/app_database.dart';

/// سطر في سجل الإشعارات/التذكيرات التي وصل موعدها.
class NotificationHistoryEntry {
  const NotificationHistoryEntry({
    this.id,
    required this.sourceKey,
    required this.kind,
    required this.title,
    required this.body,
    this.target,
    required this.scheduledAt,
    required this.recordedAt,
    this.readAt,
  });

  final int? id;

  /// مفتاح المصدر مثل cheque:12 أو custom:3.
  final String sourceKey;

  /// نوع التذكير المحفوظ (اسم ReminderType).
  final String kind;
  final String title;
  final String body;

  /// وجهة الانتقال عند الضغط (اسم ReminderTarget).
  final String? target;
  final DateTime scheduledAt;
  final DateTime recordedAt;
  final DateTime? readAt;

  bool get isRead => readAt != null;

  factory NotificationHistoryEntry.fromMap(Map<String, dynamic> map) {
    final recorded = parseDate(map['recorded_at']) ?? DateTime.now();
    return NotificationHistoryEntry(
      id: parseIntOrNull(map['id']),
      sourceKey: (map['source_key'] as String?) ?? '',
      kind: (map['kind'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      body: (map['body'] as String?) ?? '',
      target: map['target'] as String?,
      scheduledAt: parseDate(map['scheduled_at']) ?? recorded,
      recordedAt: recorded,
      readAt: parseDate(map['read_at']),
    );
  }
}

/// التذكيرات المخصصة وسجل الإشعارات (schema v6).
class ReminderRepository {
  ReminderRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  // ---------- التذكيرات المخصصة ----------

  Future<List<CustomReminder>> listCustomReminders() async {
    final rows = await _db.query(
      'custom_reminders',
      where: 'deleted_at IS NULL',
      orderBy: 'remind_at ASC, id ASC',
    );
    return rows.map(CustomReminder.fromMap).toList();
  }

  Future<CustomReminder> saveCustomReminder(CustomReminder reminder) async {
    final stamp = isoNow();
    final id = reminder.id;
    if (id == null) {
      final values = reminder.toMap()
        ..remove('id')
        ..['updated_at'] = stamp;
      final newId = await _db.insert('custom_reminders', values);
      return _withId(reminder, newId, stamp);
    }
    final values = reminder.toMap()
      ..['id'] = id
      ..['updated_at'] = stamp;
    await _db.update(
      'custom_reminders',
      values,
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    return _withId(reminder, id, stamp);
  }

  CustomReminder _withId(CustomReminder reminder, int id, String updatedAt) {
    return CustomReminder(
      id: id,
      title: reminder.title,
      body: reminder.body,
      remindAt: reminder.remindAt,
      repeat: reminder.repeat,
      enabled: reminder.enabled,
      createdAt: reminder.createdAt,
      updatedAt: DateTime.tryParse(updatedAt) ?? reminder.updatedAt,
      deletedAt: reminder.deletedAt,
    );
  }

  Future<void> setCustomReminderEnabled(int id, bool enabled) async {
    await _db.update(
      'custom_reminders',
      <String, Object?>{
        'enabled': boolToInt(enabled),
        'updated_at': isoNow(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> deleteCustomReminder(int id) async {
    final stamp = isoNow();
    await _db.update(
      'custom_reminders',
      <String, Object?>{
        'deleted_at': stamp,
        'updated_at': stamp,
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  // ---------- سجل الإشعارات ----------

  /// يسجل تذكيراً فات موعده مرة واحدة فقط لنفس المصدر والموعد.
  Future<void> recordHistory({
    required String sourceKey,
    required String kind,
    required String title,
    required String body,
    String? target,
    required DateTime scheduledAt,
  }) async {
    await _db.insert(
      'notification_history',
      <String, Object?>{
        'source_key': sourceKey,
        'kind': kind,
        'title': title,
        'body': body,
        'target': target,
        'scheduled_at': scheduledAt.toIso8601String(),
        'recorded_at': isoNow(),
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  /// يحذف السجلات الأقدم من [keepDays] يوماً.
  Future<int> pruneHistory({int keepDays = 30}) async {
    final days = keepDays <= 0 ? 1 : keepDays;
    final cutoff = DateTime.now()
        .subtract(Duration(days: days))
        .toIso8601String();
    return _db.delete(
      'notification_history',
      where: 'scheduled_at < ?',
      whereArgs: <Object?>[cutoff],
    );
  }

  Future<List<NotificationHistoryEntry>> listHistory({int limit = 50}) async {
    final rows = await _db.query(
      'notification_history',
      orderBy: 'scheduled_at DESC, id DESC',
      limit: limit,
    );
    return rows.map(NotificationHistoryEntry.fromMap).toList();
  }

  Future<int> unreadHistoryCount() async {
    final rows = await _db.rawQuery(
      'SELECT COUNT(*) AS count FROM notification_history WHERE read_at IS NULL',
    );
    return rows.isEmpty ? 0 : parseInteger(rows.first['count']);
  }

  Future<void> markRead(int id) async {
    await _db.update(
      'notification_history',
      <String, Object?>{'read_at': isoNow()},
      where: 'id = ? AND read_at IS NULL',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> markAllRead() async {
    await _db.update(
      'notification_history',
      <String, Object?>{'read_at': isoNow()},
      where: 'read_at IS NULL',
    );
  }

  /// مفاتيح (source_key|scheduled_at) المسجلة بالفعل لمنع التكرار.
  Future<Set<String>> recordedKeys() async {
    final rows = await _db.query(
      'notification_history',
      columns: <String>['source_key', 'scheduled_at'],
    );
    return <String>{
      for (final row in rows) '${row['source_key']}|${row['scheduled_at']}',
    };
  }
}
