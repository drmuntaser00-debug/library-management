import 'package:sqflite/sqflite.dart';

/// إضافات المخطط للإصدار 7: المسمى الوظيفي للمستخدم (شاشة البداية حسب الوظيفة)
/// وتوسيع قيد الأدوار في جدول users ليقبل كل أدوار الوظائف (كاشير، مطبخ، ويتر...).
/// تُنفَّذ بفحص الأعمدة والجداول عند كل فتح لتعمل على القواعد القديمة والجديدة.
class SchemaV7 {
  SchemaV7._();

  static Future<void> ensure(Database db) async {
    await _addColumnIfMissing(db, 'users', 'job_title', 'TEXT');
    await _relaxUsersRoleCheck(db);
  }

  static Future<void> _addColumnIfMissing(
    Database db,
    String table,
    String column,
    String definition,
  ) async {
    final columns = await db.rawQuery('PRAGMA table_info($table)');
    final exists = columns.any((row) => row['name'] == column);
    if (!exists) {
      await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    }
  }

  /// القواعد القديمة فيها CHECK يحصر الأدوار في ثلاثة فقط؛ نعيد بناء الجدول بدونه
  /// حتى تُحفظ أدوار الوظائف الجاهزة (cashier/kitchen/waiter/...).
  static Future<void> _relaxUsersRoleCheck(Database db) async {
    final rows = await db.rawQuery(
      "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'users'",
    );
    if (rows.isEmpty) return;
    final sql = (rows.first['sql'] as String?) ?? '';
    if (!sql.contains("CHECK (role IN ('superAdmin', 'admin', 'employee'))")) return;
    await db.execute('PRAGMA foreign_keys = OFF');
    try {
      await db.execute('''
        CREATE TABLE users_migrated (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          username TEXT NOT NULL UNIQUE,
          email TEXT,
          full_name TEXT,
          phone TEXT,
          password_hash TEXT NOT NULL,
          password_salt TEXT NOT NULL,
          role TEXT NOT NULL DEFAULT 'employee',
          job_title TEXT,
          is_active INTEGER NOT NULL DEFAULT 1,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT
        )
      ''');
      await db.execute('''
        INSERT INTO users_migrated (id, username, email, full_name, phone, password_hash, password_salt, role, job_title, is_active, created_at, updated_at, deleted_at)
        SELECT id, username, email, full_name, phone, password_hash, password_salt, role, job_title, is_active, created_at, updated_at, deleted_at FROM users
      ''');
      await db.execute('DROP TABLE users');
      await db.execute('ALTER TABLE users_migrated RENAME TO users');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_users_role ON users(role)');
    } finally {
      await db.execute('PRAGMA foreign_keys = ON');
    }
  }
}
