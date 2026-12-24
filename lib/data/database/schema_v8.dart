import 'package:sqflite/sqflite.dart';

/// إضافات المخطط للإصدار 8: مكتبة المذاكرة / كافيه الدراسة.
/// الجداول: الكراسي، الزيارات، الحسابات المفتوحة (التاب)، عناصر التاب، الكاميرات.
/// تُنشأ بـ IF NOT EXISTS عند كل فتح لتعمل على القواعد القديمة والجديدة.
class SchemaV8 {
  SchemaV8._();

  static Future<void> ensure(Database db) async {
    for (final statement in _statements) {
      await db.execute(statement);
    }
  }

  static const List<String> _statements = <String>[
    '''
    CREATE TABLE IF NOT EXISTS study_seats (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      branch_id INTEGER,
      code TEXT NOT NULL,
      name TEXT,
      kind TEXT NOT NULL DEFAULT 'seat',
      status TEXT NOT NULL DEFAULT 'free',
      current_member_id INTEGER,
      current_visit_id INTEGER,
      sort_order INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_study_seats_branch ON study_seats(branch_id)',
    'CREATE INDEX IF NOT EXISTS idx_study_seats_status ON study_seats(status)',
    '''
    CREATE TABLE IF NOT EXISTS study_visits (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      branch_id INTEGER,
      member_id INTEGER NOT NULL,
      seat_id INTEGER,
      check_in_at TEXT NOT NULL,
      check_out_at TEXT,
      status TEXT NOT NULL DEFAULT 'open',
      billing_type TEXT NOT NULL DEFAULT 'hourly',
      amount REAL NOT NULL DEFAULT 0,
      charged_to_account INTEGER NOT NULL DEFAULT 0,
      settled INTEGER NOT NULL DEFAULT 0,
      notes TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_study_visits_member ON study_visits(member_id)',
    'CREATE INDEX IF NOT EXISTS idx_study_visits_status ON study_visits(status)',
    'CREATE INDEX IF NOT EXISTS idx_study_visits_checkin ON study_visits(check_in_at)',
    '''
    CREATE TABLE IF NOT EXISTS study_tabs (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      branch_id INTEGER,
      member_id INTEGER NOT NULL,
      visit_id INTEGER,
      status TEXT NOT NULL DEFAULT 'open',
      total REAL NOT NULL DEFAULT 0,
      payment_method TEXT,
      opened_at TEXT NOT NULL,
      settled_at TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_study_tabs_member ON study_tabs(member_id)',
    'CREATE INDEX IF NOT EXISTS idx_study_tabs_status ON study_tabs(status)',
    '''
    CREATE TABLE IF NOT EXISTS study_tab_items (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      tab_id INTEGER NOT NULL,
      product_id INTEGER,
      product_name TEXT NOT NULL,
      barcode TEXT,
      quantity REAL NOT NULL DEFAULT 1,
      unit_price REAL NOT NULL DEFAULT 0,
      total REAL NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL,
      FOREIGN KEY (tab_id) REFERENCES study_tabs(id) ON DELETE CASCADE
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_study_tab_items_tab ON study_tab_items(tab_id)',
    'CREATE INDEX IF NOT EXISTS idx_study_tab_items_product ON study_tab_items(product_id)',
    '''
    CREATE TABLE IF NOT EXISTS study_cameras (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      branch_id INTEGER,
      name TEXT NOT NULL,
      rtsp_url TEXT NOT NULL,
      hls_url TEXT,
      username TEXT,
      password TEXT,
      enabled INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_study_cameras_branch ON study_cameras(branch_id)',
  ];
}
