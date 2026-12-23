import 'package:sqflite/sqflite.dart';

import '../../utils/type_parsers.dart';

/// تعريف قاعدة البيانات المحلية (SQLite) وإصدارات المخطط.
/// القاعدة هي المصدر الوحيد للحقيقة (single source of truth) والتطبيق يعمل دون إنترنت.
class DatabaseSchema {
  DatabaseSchema._();

  /// الإصدار 3: مخزون لكل فرع (product_stock)، دفعات وصلاحية للصيدليات (product_batches)،
  /// طاولات المطاعم (restaurant_tables) وحقول نوع/حالة الطلب على المبيعات.
  static const int version = 3;

  static const List<String> _createStatements = <String>[
    '''
    CREATE TABLE branches (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      code TEXT UNIQUE,
      address TEXT,
      phone TEXT,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT
    )
    ''',
    '''
    CREATE TABLE subscription_plans (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      code TEXT NOT NULL UNIQUE,
      name TEXT NOT NULL,
      name_ar TEXT NOT NULL,
      price REAL NOT NULL DEFAULT 0,
      duration_days INTEGER NOT NULL DEFAULT 30,
      max_users INTEGER NOT NULL DEFAULT 3,
      max_subscribers INTEGER NOT NULL DEFAULT 100,
      max_products INTEGER NOT NULL DEFAULT 500,
      features TEXT,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''',
    '''
    CREATE TABLE users (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      username TEXT NOT NULL UNIQUE,
      email TEXT,
      full_name TEXT,
      phone TEXT,
      password_hash TEXT NOT NULL,
      password_salt TEXT NOT NULL,
      role TEXT NOT NULL DEFAULT 'employee' CHECK (role IN ('superAdmin', 'admin', 'employee')),
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT
    )
    ''',
    'CREATE INDEX idx_users_role ON users(role)',
    '''
    CREATE TABLE employees (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      user_id INTEGER,
      name TEXT NOT NULL,
      email TEXT,
      phone TEXT,
      position TEXT,
      salary REAL NOT NULL DEFAULT 0,
      is_active INTEGER NOT NULL DEFAULT 1,
      hire_date TEXT,
      notes TEXT,
      branch_id INTEGER,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT,
      FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE SET NULL
    )
    ''',
    'CREATE INDEX idx_employees_user ON employees(user_id)',
    '''
    CREATE TABLE subscribers (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      phone TEXT,
      notes TEXT,
      status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'expired', 'pending')),
      plan_id INTEGER,
      subscription_type TEXT,
      subscription_amount REAL NOT NULL DEFAULT 0,
      registration_date TEXT NOT NULL,
      end_date TEXT,
      debts REAL NOT NULL DEFAULT 0,
      last_payment_date TEXT,
      branch_id INTEGER,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT,
      FOREIGN KEY (plan_id) REFERENCES subscription_plans(id) ON DELETE SET NULL
    )
    ''',
    'CREATE INDEX idx_subscribers_name ON subscribers(name)',
    'CREATE INDEX idx_subscribers_phone ON subscribers(phone)',
    'CREATE INDEX idx_subscribers_status ON subscribers(status)',
    'CREATE INDEX idx_subscribers_end_date ON subscribers(end_date)',
    'CREATE INDEX idx_subscribers_branch ON subscribers(branch_id)',
    '''
    CREATE TABLE subscriptions (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      subscriber_id INTEGER NOT NULL,
      plan_id INTEGER,
      type TEXT,
      amount REAL NOT NULL DEFAULT 0,
      start_date TEXT NOT NULL,
      end_date TEXT NOT NULL,
      is_paid INTEGER NOT NULL DEFAULT 1,
      notes TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT,
      FOREIGN KEY (subscriber_id) REFERENCES subscribers(id) ON DELETE CASCADE,
      FOREIGN KEY (plan_id) REFERENCES subscription_plans(id) ON DELETE SET NULL
    )
    ''',
    'CREATE INDEX idx_subscriptions_subscriber ON subscriptions(subscriber_id)',
    '''
    CREATE TABLE products (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      barcode TEXT,
      category TEXT,
      buy_price REAL NOT NULL DEFAULT 0,
      sell_price REAL NOT NULL DEFAULT 0,
      stock REAL NOT NULL DEFAULT 0,
      min_stock REAL NOT NULL DEFAULT 0,
      unit TEXT NOT NULL DEFAULT 'قطعة',
      description TEXT,
      branch_id INTEGER,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT
    )
    ''',
    'CREATE INDEX idx_products_barcode ON products(barcode)',
    'CREATE INDEX idx_products_category ON products(category)',
    'CREATE INDEX idx_products_branch ON products(branch_id)',
    '''
    CREATE TABLE product_stock (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      product_id INTEGER NOT NULL,
      branch_id INTEGER NOT NULL,
      quantity REAL NOT NULL DEFAULT 0,
      updated_at TEXT NOT NULL,
      UNIQUE (product_id, branch_id),
      FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE CASCADE,
      FOREIGN KEY (branch_id) REFERENCES branches(id) ON DELETE CASCADE
    )
    ''',
    'CREATE INDEX idx_product_stock_product ON product_stock(product_id)',
    'CREATE INDEX idx_product_stock_branch ON product_stock(branch_id)',
    '''
    CREATE TABLE product_batches (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      product_id INTEGER NOT NULL,
      branch_id INTEGER,
      batch_no TEXT,
      expiry_date TEXT,
      quantity REAL NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE CASCADE
    )
    ''',
    'CREATE INDEX idx_product_batches_product ON product_batches(product_id)',
    'CREATE INDEX idx_product_batches_expiry ON product_batches(expiry_date)',
    '''
    CREATE TABLE inventory_movements (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      product_id INTEGER NOT NULL,
      type TEXT NOT NULL,
      quantity REAL NOT NULL,
      old_stock REAL NOT NULL DEFAULT 0,
      new_stock REAL NOT NULL DEFAULT 0,
      cost REAL NOT NULL DEFAULT 0,
      notes TEXT,
      branch_id INTEGER,
      created_at TEXT NOT NULL,
      FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE CASCADE
    )
    ''',
    'CREATE INDEX idx_inventory_movements_product ON inventory_movements(product_id)',
    '''
    CREATE TABLE restaurant_tables (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      branch_id INTEGER,
      number TEXT NOT NULL,
      name TEXT,
      capacity INTEGER NOT NULL DEFAULT 4,
      status TEXT NOT NULL DEFAULT 'free',
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT
    )
    ''',
    'CREATE INDEX idx_restaurant_tables_branch ON restaurant_tables(branch_id)',
    '''
    CREATE TABLE sales (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      invoice_number TEXT NOT NULL UNIQUE,
      subscriber_id INTEGER,
      customer_name TEXT,
      subtotal REAL NOT NULL DEFAULT 0,
      discount REAL NOT NULL DEFAULT 0,
      tax_amount REAL NOT NULL DEFAULT 0,
      total_amount REAL NOT NULL DEFAULT 0,
      paid_amount REAL NOT NULL DEFAULT 0,
      remaining_amount REAL NOT NULL DEFAULT 0,
      payment_method TEXT NOT NULL DEFAULT 'cash',
      status TEXT NOT NULL DEFAULT 'completed',
      table_id INTEGER,
      order_type TEXT NOT NULL DEFAULT 'dine_in',
      order_status TEXT NOT NULL DEFAULT 'completed',
      notes TEXT,
      sale_date TEXT NOT NULL,
      branch_id INTEGER,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT,
      FOREIGN KEY (subscriber_id) REFERENCES subscribers(id) ON DELETE SET NULL
    )
    ''',
    'CREATE INDEX idx_sales_date ON sales(sale_date)',
    'CREATE INDEX idx_sales_subscriber ON sales(subscriber_id)',
    'CREATE INDEX idx_sales_branch ON sales(branch_id)',
    'CREATE INDEX idx_sales_table ON sales(table_id)',
    '''
    CREATE TABLE sale_items (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      sale_id INTEGER NOT NULL,
      product_id INTEGER,
      product_name TEXT NOT NULL,
      quantity REAL NOT NULL,
      unit_price REAL NOT NULL,
      total REAL NOT NULL,
      created_at TEXT NOT NULL,
      FOREIGN KEY (sale_id) REFERENCES sales(id) ON DELETE CASCADE,
      FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE SET NULL
    )
    ''',
    'CREATE INDEX idx_sale_items_sale ON sale_items(sale_id)',
    'CREATE INDEX idx_sale_items_product ON sale_items(product_id)',
    '''
    CREATE TABLE payments (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      subscriber_id INTEGER,
      sale_id INTEGER,
      type TEXT NOT NULL,
      amount REAL NOT NULL,
      payment_method TEXT,
      previous_debt REAL NOT NULL DEFAULT 0,
      new_debt REAL NOT NULL DEFAULT 0,
      notes TEXT,
      paid_at TEXT NOT NULL,
      created_at TEXT NOT NULL,
      FOREIGN KEY (subscriber_id) REFERENCES subscribers(id) ON DELETE SET NULL,
      FOREIGN KEY (sale_id) REFERENCES sales(id) ON DELETE SET NULL
    )
    ''',
    'CREATE INDEX idx_payments_subscriber ON payments(subscriber_id)',
    'CREATE INDEX idx_payments_sale ON payments(sale_id)',
    '''
    CREATE TABLE debts (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      subscriber_id INTEGER NOT NULL,
      sale_id INTEGER,
      type TEXT NOT NULL DEFAULT 'charge',
      amount REAL NOT NULL,
      balance_after REAL NOT NULL DEFAULT 0,
      notes TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT,
      FOREIGN KEY (subscriber_id) REFERENCES subscribers(id) ON DELETE CASCADE,
      FOREIGN KEY (sale_id) REFERENCES sales(id) ON DELETE SET NULL
    )
    ''',
    'CREATE INDEX idx_debts_subscriber ON debts(subscriber_id)',
    '''
    CREATE TABLE settings (
      key TEXT PRIMARY KEY,
      value TEXT,
      updated_at TEXT NOT NULL
    )
    ''',
    '''
    CREATE TABLE sync_outbox (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      entity TEXT NOT NULL,
      entity_id TEXT,
      operation TEXT NOT NULL,
      payload TEXT,
      created_at TEXT NOT NULL,
      synced_at TEXT
    )
    ''',
    'CREATE INDEX idx_sync_outbox_synced ON sync_outbox(synced_at)',
  ];

  static Future<void> onCreate(Database db, int version) async {
    for (final statement in _createStatements) {
      await db.execute(statement);
    }
    await _seedDefaults(db);
    await _assignLegacyDataToDefaultBranch(db);
    await _seedProductStock(db);
  }

  /// ترقيات المخطط: كل إصدار يضيف أوامره هنا ثم يُرفع [version].
  static Future<void> onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS branches (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          code TEXT UNIQUE,
          address TEXT,
          phone TEXT,
          is_active INTEGER NOT NULL DEFAULT 1,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT
        )
      ''');
      await _addColumnIfMissing(db, 'employees', 'branch_id');
      await _addColumnIfMissing(db, 'subscribers', 'branch_id');
      await _addColumnIfMissing(db, 'products', 'branch_id');
      await _addColumnIfMissing(db, 'sales', 'branch_id');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_subscribers_branch ON subscribers(branch_id)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_products_branch ON products(branch_id)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_sales_branch ON sales(branch_id)',
      );
    }
    if (oldVersion < 3) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS product_stock (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          product_id INTEGER NOT NULL,
          branch_id INTEGER NOT NULL,
          quantity REAL NOT NULL DEFAULT 0,
          updated_at TEXT NOT NULL,
          UNIQUE (product_id, branch_id),
          FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE CASCADE,
          FOREIGN KEY (branch_id) REFERENCES branches(id) ON DELETE CASCADE
        )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_product_stock_product ON product_stock(product_id)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_product_stock_branch ON product_stock(branch_id)',
      );
      await db.execute('''
        CREATE TABLE IF NOT EXISTS product_batches (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          product_id INTEGER NOT NULL,
          branch_id INTEGER,
          batch_no TEXT,
          expiry_date TEXT,
          quantity REAL NOT NULL DEFAULT 0,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE CASCADE
        )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_product_batches_product ON product_batches(product_id)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_product_batches_expiry ON product_batches(expiry_date)',
      );
      await db.execute('''
        CREATE TABLE IF NOT EXISTS restaurant_tables (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          branch_id INTEGER,
          number TEXT NOT NULL,
          name TEXT,
          capacity INTEGER NOT NULL DEFAULT 4,
          status TEXT NOT NULL DEFAULT 'free',
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT
        )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_restaurant_tables_branch ON restaurant_tables(branch_id)',
      );
      await _addColumnIfMissing(db, 'inventory_movements', 'branch_id');
      await _addColumnIfMissing(db, 'sales', 'table_id');
      await _addColumnIfMissing(
        db,
        'sales',
        'order_type',
        definition: "TEXT NOT NULL DEFAULT 'dine_in'",
      );
      await _addColumnIfMissing(
        db,
        'sales',
        'order_status',
        definition: "TEXT NOT NULL DEFAULT 'completed'",
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_sales_table ON sales(table_id)',
      );
    }
    await _seedDefaults(db);
    await _assignLegacyDataToDefaultBranch(db);
    await _seedProductStock(db);
  }

  static Future<void> _addColumnIfMissing(
    Database db,
    String table,
    String column, {
    String definition = 'INTEGER',
  }) async {
    final info = await db.rawQuery('PRAGMA table_info($table)');
    final exists = info.any((row) => row['name'] == column);
    if (!exists) {
      await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    }
  }

  static Future<void> onOpen(Database db) async {
    await _seedDefaults(db);
    await _assignLegacyDataToDefaultBranch(db);
    await _seedProductStock(db);
  }

  /// يضمن وجود فرع رئيسي وربط البيانات القديمة (بدون فرع) به.
  static Future<void> _assignLegacyDataToDefaultBranch(
    DatabaseExecutor db,
  ) async {
    final rows = await db.query('branches', limit: 1);
    if (rows.isEmpty) return;
    final defaultBranchId = rows.first['id'];
    for (final table in <String>['subscribers', 'products', 'sales', 'employees']) {
      await db.rawUpdate(
        'UPDATE $table SET branch_id = ? WHERE branch_id IS NULL',
        <Object?>[defaultBranchId],
      );
    }
  }

  /// ينقل المخزون القديم (products.stock) إلى الفرع الرئيسي في product_stock
  /// لأي منتج ليس له صفوف مخزون بعد. عملية آمنة ومتكررة (idempotent).
  static Future<void> _seedProductStock(DatabaseExecutor db) async {
    final hasBranches = await db.query('branches', columns: <String>['id'], limit: 1);
    if (hasBranches.isEmpty) return;
    final mainBranchId = hasBranches.first['id'];
    await db.rawInsert('''
      INSERT OR IGNORE INTO product_stock (product_id, branch_id, quantity, updated_at)
      SELECT p.id, COALESCE(p.branch_id, ?), p.stock, p.updated_at
      FROM products p
      WHERE NOT EXISTS (SELECT 1 FROM product_stock ps WHERE ps.product_id = p.id)
    ''', <Object?>[mainBranchId]);
  }

  static Future<void> _seedDefaults(DatabaseExecutor db) async {
    final now = isoNow();

    // الفرع الرئيسي الافتراضي.
    await db.insert(
      'branches',
      <String, Object?>{
        'name': 'الفرع الرئيسي',
        'code': 'MAIN',
        'is_active': 1,
        'created_at': now,
        'updated_at': now,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );

    final settings = <String, String>{
      'app_name': 'نظام إدارة المكتبة',
      'currency': 'جنيه',
      'tax_rate': '15',
      'discounts_enabled': '1',
      'monthly_price': '100',
      'quarterly_price': '280',
      'half_year_price': '500',
      'yearly_price': '900',
      'default_salary': '3000',
      'min_stock_alert': '10',
      'late_fee_percentage': '5',
      'business_type': 'library',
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

    final plans = <Map<String, Object?>>[
      <String, Object?>{
        'code': 'monthly',
        'name': 'Monthly',
        'name_ar': 'شهري',
        'price': 100.0,
        'duration_days': 30,
        'max_users': 3,
        'max_subscribers': 100,
        'max_products': 500,
        'features': '["اشتراك شهري لمدة 30 يوماً"]',
      },
      <String, Object?>{
        'code': 'quarterly',
        'name': 'Quarterly',
        'name_ar': 'ربع سنوي',
        'price': 280.0,
        'duration_days': 90,
        'max_users': 5,
        'max_subscribers': 500,
        'max_products': 2000,
        'features': '["اشتراك ربع سنوي لمدة 90 يوماً"]',
      },
      <String, Object?>{
        'code': 'half_yearly',
        'name': 'Half Yearly',
        'name_ar': 'نصف سنوي',
        'price': 500.0,
        'duration_days': 180,
        'max_users': 10,
        'max_subscribers': 1000,
        'max_products': 5000,
        'features': '["اشتراك نصف سنوي لمدة 180 يوماً"]',
      },
      <String, Object?>{
        'code': 'yearly',
        'name': 'Yearly',
        'name_ar': 'سنوي',
        'price': 900.0,
        'duration_days': 365,
        'max_users': 20,
        'max_subscribers': 5000,
        'max_products': 10000,
        'features': '["اشتراك سنوي لمدة 365 يوماً"]',
      },
    ];
    for (final plan in plans) {
      await db.insert(
        'subscription_plans',
        <String, Object?>{
          ...plan,
          'is_active': 1,
          'created_at': now,
          'updated_at': now,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
  }
}
