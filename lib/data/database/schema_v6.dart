import 'package:sqflite/sqflite.dart';

/// إضافات المخطط للإصدار 6: التذكيرات المخصصة وسجل الإشعارات.
/// تُنشأ بـ IF NOT EXISTS عند كل فتح لتعمل على القواعد القديمة والجديدة.
class SchemaV6 {
  SchemaV6._();

  static Future<void> ensure(Database db) async {
    for (final statement in _statements) {
      await db.execute(statement);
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
