import 'package:sqflite/sqflite.dart';

/// إضافات المخطط للإصدار 6: التذكيرات المخصصة وسجل الإشعارات.
/// تُنشأ بـ IF NOT EXISTS عند كل فتح لتعمل على القواعد القديمة والجديدة.
class SchemaV6 {
  SchemaV6._();

  static Future<void> ensure(Database db) async {
    for (final statement in _statements) {
      await db.execute(statement);
    }
    await _widenUserRoles(db);
  }

  /// يوسّع عمود دور المستخدم ليسمح بأدوار الوظائف الجاهزة (كاشير، مطبخ،
  /// صيدلي...) بدل القيد القديم الثلاثي، مع نسخ كل الصفوف كما هي.
  static Future<void> _widenUserRoles(Database db) async {
    try {
      final rows = await db.rawQuery(
        "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'users'",
      );
      final sql = rows.isEmpty ? '' : ((rows.first['sql'] as String?) ?? '');
      if (!sql.contains('CHECK')) return;
      if (!sql.contains("role IN ('superAdmin', 'admin', 'employee')")) return;
      await db.execute('PRAGMA foreign_keys = OFF');
      await db.execute('ALTER TABLE users RENAME TO users_legacy_v6');
      await db.execute('''
        CREATE TABLE users (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          username TEXT NOT NULL UNIQUE,
          email TEXT,
          full_name TEXT,
          phone TEXT,
          password_hash TEXT NOT NULL,
          password_salt TEXT NOT NULL,
          role TEXT NOT NULL DEFAULT 'employee',
          is_active INTEGER NOT NULL DEFAULT 1,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT
        )
      ''');
      await db.execute('''
        INSERT INTO users (id, username, email, full_name, phone, password_hash, password_salt, role, is_active, created_at, updated_at, deleted_at)
        SELECT id, username, email, full_name, phone, password_hash, password_salt, role, is_active, created_at, updated_at, deleted_at
        FROM users_legacy_v6
      ''');
      await db.execute('DROP TABLE users_legacy_v6');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_users_role ON users(role)');
    } catch (_) {
      // لو فشل التوسيع لأي سبب يبقى القيد القديم كما هو ولا يتوقف فتح التطبيق.
    } finally {
      try {
        await db.execute('PRAGMA foreign_keys = ON');
      } catch (_) {}
    }
  }

  static const List<String> _statements = <String>[
    '''
    CREATE TABLE IF NOT EXISTS custom_reminders (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      title TEXT NOT NULL,
      body TEXT,
      remind_at TEXT NOT NULL,
      repeat_rule TEXT NOT NULL DEFAULT 'none',
      enabled INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_custom_reminders_at ON custom_reminders(remind_at)',
    '''
    CREATE TABLE IF NOT EXISTS notification_history (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      source_key TEXT NOT NULL,
      kind TEXT NOT NULL,
      title TEXT NOT NULL,
      body TEXT NOT NULL,
      target TEXT,
      scheduled_at TEXT NOT NULL,
      recorded_at TEXT NOT NULL,
      read_at TEXT
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_notification_history_time ON notification_history(scheduled_at)',
    'CREATE UNIQUE INDEX IF NOT EXISTS idx_notification_history_key '
        'ON notification_history(source_key, scheduled_at)',
  ];
}
