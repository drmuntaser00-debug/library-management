import 'package:sqflite/sqflite.dart';

import '../../utils/type_parsers.dart';

/// إضافات المخطط للإصدار 4 (اشتراك المنصة، سجل التدقيق، الموردون والمشتريات،
/// نقاط الولاء). تُنشأ بـ IF NOT EXISTS عند كل فتح قاعدة بيانات — مثل مشغلات
/// المزامنة — فتعمل على القواعد القديمة والجديدة بدون إلزام بترقية الإصدار.
class SchemaV4 {
  SchemaV4._();

  static Future<void> ensure(Database db) async {
    for (final statement in _statements) {
      await db.execute(statement);
    }
    await _addColumnIfMissing(db, 'subscribers', 'loyalty_points', 'REAL NOT NULL DEFAULT 0');
    await _seedDefaults(db);
  }

  static Future<void> _addColumnIfMissing(
    Database db,
    String table,
    String column,
    String definition,
  ) async {
    final info = await db.rawQuery('PRAGMA table_info($table)');
    final exists = info.any((row) => row['name'] == column);
    if (!exists) {
      await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    }
  }

  static Future<void> _seedDefaults(Database db) async {
    final now = isoNow();

    // اشتراك المنصة الافتراضي: ترخيص محلي مجاني بلا تاريخ انتهاء.
    final tenantRows = await db.query('tenant_subscriptions', limit: 1);
    if (tenantRows.isEmpty) {
      await db.insert('tenant_subscriptions', <String, Object?>{
        'plan_code': 'local',
        'plan_name': 'Free / Local',
        'price': 0.0,
        'starts_at': now,
        'expires_at': null,
        'max_users': 1,
        'max_branches': 1,
        'max_products': -1,
        'max_subscribers': -1,
        'status': 'active',
        'notes': 'ترخيص محلي مجاني افتراضي',
        'created_at': now,
        'updated_at': now,
      });
    }

    final settings = <String, String>{
      'loyalty_enabled': '1',
      'loyalty_earn_rate': '0.05',
      'loyalty_point_value': '1.0',
      'loyalty_max_redeem_percent': '50',
    };
    for (final entry in settings.entries) {
      await db.insert(
        'settings',
        <String, Object?>{
          'key': entry.key,
          'value': entry.value,
          'updated_at': now,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
  }

  static const List<String> _statements = <String>[
    '''
    CREATE TABLE IF NOT EXISTS suppliers (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      phone TEXT,
      email TEXT,
      address TEXT,
      notes TEXT,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT
    )
    ''',
    '''
    CREATE TABLE IF NOT EXISTS purchase_orders (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      supplier_id INTEGER,
      invoice_no TEXT NOT NULL,
      purchase_date TEXT NOT NULL,
      total_amount REAL NOT NULL DEFAULT 0,
      paid_amount REAL NOT NULL DEFAULT 0,
      notes TEXT,
      branch_id INTEGER,
      status TEXT NOT NULL DEFAULT 'received',
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT,
      FOREIGN KEY (supplier_id) REFERENCES suppliers(id) ON DELETE SET NULL
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_purchase_orders_supplier ON purchase_orders(supplier_id)',
    'CREATE INDEX IF NOT EXISTS idx_purchase_orders_date ON purchase_orders(purchase_date)',
    '''
    CREATE TABLE IF NOT EXISTS purchase_items (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      purchase_id INTEGER NOT NULL,
      product_id INTEGER,
      product_name TEXT NOT NULL,
      quantity REAL NOT NULL,
      unit_cost REAL NOT NULL DEFAULT 0,
      total REAL NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL,
      FOREIGN KEY (purchase_id) REFERENCES purchase_orders(id) ON DELETE CASCADE,
      FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE SET NULL
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_purchase_items_purchase ON purchase_items(purchase_id)',
    '''
    CREATE TABLE IF NOT EXISTS loyalty_transactions (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      subscriber_id INTEGER NOT NULL,
      sale_id INTEGER,
      type TEXT NOT NULL DEFAULT 'earn',
      points REAL NOT NULL DEFAULT 0,
      notes TEXT,
      created_at TEXT NOT NULL,
      FOREIGN KEY (subscriber_id) REFERENCES subscribers(id) ON DELETE CASCADE
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_loyalty_transactions_subscriber ON loyalty_transactions(subscriber_id)',
    '''
    CREATE TABLE IF NOT EXISTS tenant_subscriptions (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      plan_code TEXT NOT NULL,
      plan_name TEXT NOT NULL,
      price REAL NOT NULL DEFAULT 0,
      starts_at TEXT NOT NULL,
      expires_at TEXT,
      max_users INTEGER NOT NULL DEFAULT -1,
      max_branches INTEGER NOT NULL DEFAULT -1,
      max_products INTEGER NOT NULL DEFAULT -1,
      max_subscribers INTEGER NOT NULL DEFAULT -1,
      status TEXT NOT NULL DEFAULT 'active',
      notes TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''',
    '''
    CREATE TABLE IF NOT EXISTS audit_logs (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      entity TEXT NOT NULL,
      entity_id TEXT,
      action TEXT NOT NULL,
      summary TEXT,
      created_at TEXT NOT NULL
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_audit_logs_entity ON audit_logs(entity)',
    'CREATE INDEX IF NOT EXISTS idx_audit_logs_created ON audit_logs(created_at)',
  ];
}
