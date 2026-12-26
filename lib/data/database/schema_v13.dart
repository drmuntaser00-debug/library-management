import 'package:sqflite/sqflite.dart';

/// إضافات المخطط للإصدار 13: وحدات الأنشطة الخدمية.
/// - appointments: المواعيد والحجز (صالونات، عيادات، خدمات).
/// تُنفَّذ بـ IF NOT EXISTS عند كل فتح.
class SchemaV13 {
  SchemaV13._();

  static const List<String> statements = <String>[
    '''
    CREATE TABLE IF NOT EXISTS appointments (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      branch_id INTEGER,
      subscriber_id INTEGER,
      customer_name TEXT NOT NULL,
      customer_phone TEXT,
      employee_id INTEGER,
      employee_name TEXT,
      service_name TEXT NOT NULL,
      price REAL NOT NULL DEFAULT 0,
      start_at TEXT NOT NULL,
      end_at TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'booked',
      source TEXT NOT NULL DEFAULT 'phone',
      sale_id INTEGER,
      notes TEXT,
      user_id INTEGER,
      user_name TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_appointments_start ON appointments(start_at)',
    'CREATE INDEX IF NOT EXISTS idx_appointments_employee ON appointments(employee_id, start_at)',
    'CREATE INDEX IF NOT EXISTS idx_appointments_customer ON appointments(subscriber_id)',
  ];

  static Future<void> ensure(Database db) async {
    for (final sql in statements) {
      await db.execute(sql);
    }
  }
}
