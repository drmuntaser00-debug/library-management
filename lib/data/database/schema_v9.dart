import 'package:sqflite/sqflite.dart';

/// إضافات المخطط للإصدار 9: ربط المستخدمين بالفروع (users.branch_id).
/// تُنفَّذ بفحص الأعمدة عند كل فتح لتعمل على القواعد القديمة والجديدة.
class SchemaV9 {
  SchemaV9._();

  static Future<void> ensure(Database db) async {
    await _addBranchColumnIfMissing(db);
    await db.execute('CREATE INDEX IF NOT EXISTS idx_users_branch ON users(branch_id)');
    await _bindLegacyUsers(db);
  }

  static Future<void> _addBranchColumnIfMissing(Database db) async {
    final columns = await db.rawQuery('PRAGMA table_info(users)');
    final exists = columns.any((row) => row['name'] == 'branch_id');
    if (!exists) {
      await db.execute('ALTER TABLE users ADD COLUMN branch_id INTEGER');
    }
  }

  /// ربط الحسابات القديمة غير المدير العام:
  /// - لو فيه فرع واحد فقط، الكل يُربط بيه.
  /// - لو فيه سجل موظف مربوط بفرع، المستخدم يرث نفس الفرع.
  static Future<void> _bindLegacyUsers(Database db) async {
    try {
      final branches = await db.query(
        'branches',
        columns: <String>['id'],
        where: 'deleted_at IS NULL',
        orderBy: 'id ASC',
      );
      if (branches.isEmpty) return;
      if (branches.length == 1) {
        final id = branches.first['id'];
        await db.update(
          'users',
          <String, Object?>{'branch_id': id},
          where: "branch_id IS NULL AND role NOT IN ('admin', 'superAdmin')",
        );
        return;
      }
      final rows = await db.rawQuery(
        'SELECT user_id, branch_id FROM employees '
        'WHERE user_id IS NOT NULL AND branch_id IS NOT NULL AND deleted_at IS NULL',
      );
      for (final row in rows) {
        await db.update(
          'users',
          <String, Object?>{'branch_id': row['branch_id']},
          where: 'id = ? AND branch_id IS NULL',
          whereArgs: <Object?>[row['user_id']],
        );
      }
    } catch (_) {
      // الفشل هنا لا يوقف فتح التطبيق؛ التصفية تُطبَّق من الواجهة أيضاً.
    }
  }
}
