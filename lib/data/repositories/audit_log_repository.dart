import 'package:sqflite/sqflite.dart';

import '../../models/audit_log_entry.dart';
import '../../utils/type_parsers.dart';
import '../database/app_database.dart';

/// قراءة سجل التدقيق (يكتب تلقائياً بمشغلات قاعدة البيانات).
class AuditLogRepository {
  AuditLogRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  Future<List<AuditLogEntry>> list({String? entity, int limit = 200}) async {
    final filter = entity != null && entity.isNotEmpty && entity != 'all';
    final rows = await _db.query(
      'audit_logs',
      where: filter ? 'entity = ?' : null,
      whereArgs: filter ? <Object?>[entity] : null,
      orderBy: 'id DESC',
      limit: limit,
    );
    return rows.map(AuditLogEntry.fromMap).toList();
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
