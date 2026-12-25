import 'package:sqflite/sqflite.dart';

import '../../models/audit_log_entry.dart';
import '../../utils/type_parsers.dart';
import '../database/app_database.dart';

/// قراءة سجل التدقيق (يكتب تلقائياً بمشغلات قاعدة البيانات) مع الفاعل.
class AuditLogRepository {
  AuditLogRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  Future<List<AuditLogEntry>> list({
    String? entity,
    String? userName,
    DateTime? from,
    DateTime? to,
    int limit = 200,
  }) async {
    final where = <String>[];
    final args = <Object?>[];
    if (entity != null && entity.isNotEmpty && entity != 'all') {
      where.add('entity = ?');
      args.add(entity);
    }
    if (userName != null && userName.trim().isNotEmpty && userName != 'all') {
      where.add('user_name = ?');
      args.add(userName.trim());
    }
    if (from != null) {
      where.add('created_at >= ?');
      args.add(from.toIso8601String());
    }
    if (to != null) {
      where.add('created_at <= ?');
      args.add(to.toIso8601String());
    }
    final rows = await _db.query(
      'audit_logs',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'id DESC',
      limit: limit,
    );
    return rows.map(AuditLogEntry.fromMap).toList();
  }

  /// أسماء المستخدمين اللي لهم عمليات مسجلة.
  Future<List<String>> users() async {
    final rows = await _db.rawQuery(
      "SELECT DISTINCT user_name FROM audit_logs "
      "WHERE user_name IS NOT NULL AND TRIM(user_name) <> '' "
      'ORDER BY user_name COLLATE NOCASE',
    );
    final names = <String>[];
    for (final row in rows) {
      final name = (row['user_name'] as String? ?? '').trim();
      if (name.isNotEmpty) names.add(name);
    }
    return names;
  }

  /// ملخص حركة كل مستخدم: عدد العمليات وأنواعها وآخر وقت.
  Future<List<UserActivitySummary>> userActivity({DateTime? from, DateTime? to}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (from != null) {
      where.add('created_at >= ?');
      args.add(from.toIso8601String());
    }
    if (to != null) {
      where.add('created_at <= ?');
      args.add(to.toIso8601String());
    }
    final whereSql = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')} ';
    final rows = await _db.rawQuery(
      "SELECT MAX(user_id) AS user_id, "
      "COALESCE(NULLIF(TRIM(user_name), ''), '') AS actor, "
      'COUNT(*) AS total, '
      "SUM(CASE WHEN action = 'insert' THEN 1 ELSE 0 END) AS inserts, "
      "SUM(CASE WHEN action = 'update' THEN 1 ELSE 0 END) AS updates, "
      "SUM(CASE WHEN action = 'delete' THEN 1 ELSE 0 END) AS deletes, "
      'MAX(created_at) AS last_at '
      'FROM audit_logs '
      '$whereSql'
      'GROUP BY actor ORDER BY total DESC, last_at DESC',
      args,
    );
    return rows.map((row) {
      final lastText = row['last_at'] as String?;
      return UserActivitySummary(
        userId: parseIntOrNull(row['user_id']),
        userName: (row['actor'] as String? ?? '').trim(),
        total: parseInteger(row['total']),
        inserts: parseInteger(row['inserts']),
        updates: parseInteger(row['updates']),
        deletes: parseInteger(row['deletes']),
        lastAt: lastText == null ? null : DateTime.tryParse(lastText),
      );
    }).toList();
  }

  Future<int> count() async {
    final rows = await _db.rawQuery('SELECT COUNT(*) AS c FROM audit_logs');
    return parseInteger(rows.first['c']);
  }

  /// حذف السجلات الأقدم من تاريخ معين (تنظيف دوري).
  Future<int> purgeBefore(DateTime before) async {
    return _db.delete(
      'audit_logs',
      where: 'created_at < ?',
      whereArgs: <Object?>[before.toIso8601String()],
    );
  }
}
