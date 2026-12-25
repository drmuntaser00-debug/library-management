import 'package:sqflite/sqflite.dart';

/// إضافات المخطط للإصدار 11 (تسجيل «مين عملها»):
/// - جدول app_session (سطر واحد id = 1) فيه المستخدم الحالي؛ تقرأ منه مشغلات
///   قاعدة البيانات الفاعل تلقائياً عند أي إضافة/تعديل/حذف.
/// - أعمدة user_id / user_name في audit_logs وفي الجداول المهمة.
/// تُنفَّذ بفحص الأعمدة عند كل فتح لتعمل على القواعد القديمة والجديدة.
class SchemaV11 {
  SchemaV11._();

  /// الجداول التي تُضاف لها أعمدة الفاعل (user_id, user_name).
  static const List<String> actorTables = <String>[
    'sales',
    'payments',
    'debts',
    'subscribers',
    'subscriptions',
    'products',
    'inventory_movements',
    'purchase_orders',
    'purchase_items',
    'suppliers',
    'employees',
    'users',
    'branches',
    'restaurant_tables',
    'customer_groups',
    'postdated_cheques',
    'customer_installments',
    'stocktakes',
    'staff_shifts',
    'expenses',
    'monthly_salaries',
    'capital_movements',
  ];

  static Future<void> ensure(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_session (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        user_id INTEGER,
        user_name TEXT,
        updated_at TEXT NOT NULL
      )
    ''');
    await _addColumnIfMissing(db, 'audit_logs', 'user_id', 'INTEGER');
    await _addColumnIfMissing(db, 'audit_logs', 'user_name', 'TEXT');
    for (final table in actorTables) {
      await _addColumnIfMissing(db, table, 'user_id', 'INTEGER');
      await _addColumnIfMissing(db, table, 'user_name', 'TEXT');
    }
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_audit_logs_user ON audit_logs(user_name)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_audit_logs_user_id ON audit_logs(user_id)',
    );
  }

  static Future<void> _addColumnIfMissing(
    Database db,
    String table,
    String column,
    String definition,
  ) async {
    final info = await db.rawQuery('PRAGMA table_info($table)');
    if (info.isEmpty) return;
    final exists = info.any((row) => row['name'] == column);
    if (!exists) {
      await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    }
  }
}
