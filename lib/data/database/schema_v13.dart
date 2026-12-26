import 'package:sqflite/sqflite.dart';

/// إضافات المخطط للإصدار 13: وحدات الأنشطة الخدمية.
/// - appointments: المواعيد والحجز (صالونات، عيادات، خدمات).
/// - work_orders / work_order_items: أوامر شغل ورش السيارات (عمالة وقطع).
/// - hotel_rooms / room_bookings: غرف الفنادق وحجوزاتها.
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
    '''
    CREATE TABLE IF NOT EXISTS work_orders (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      branch_id INTEGER,
      order_no TEXT NOT NULL,
      subscriber_id INTEGER,
      customer_name TEXT NOT NULL,
      customer_phone TEXT,
      vehicle_plate TEXT,
      vehicle_model TEXT,
      odometer INTEGER,
      complaint TEXT,
      technician_id INTEGER,
      technician_name TEXT,
      status TEXT NOT NULL DEFAULT 'open',
      labor_rate REAL NOT NULL DEFAULT 0,
      opened_at TEXT NOT NULL,
      delivered_at TEXT,
      sale_id INTEGER,
      comeback_of INTEGER,
      notes TEXT,
      user_id INTEGER,
      user_name TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_work_orders_status ON work_orders(status)',
    'CREATE INDEX IF NOT EXISTS idx_work_orders_plate ON work_orders(vehicle_plate)',
    '''
    CREATE TABLE IF NOT EXISTS work_order_items (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      work_order_id INTEGER NOT NULL,
      kind TEXT NOT NULL DEFAULT 'part',
      product_id INTEGER,
      description TEXT NOT NULL,
      quantity REAL NOT NULL DEFAULT 1,
      unit_price REAL NOT NULL DEFAULT 0,
      unit_cost REAL NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      FOREIGN KEY (work_order_id) REFERENCES work_orders(id) ON DELETE CASCADE
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_work_order_items_order ON work_order_items(work_order_id)',
    '''
    CREATE TABLE IF NOT EXISTS hotel_rooms (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      branch_id INTEGER,
      number TEXT NOT NULL,
      room_type TEXT,
      rate REAL NOT NULL DEFAULT 0,
      capacity INTEGER NOT NULL DEFAULT 2,
      status TEXT NOT NULL DEFAULT 'available',
      notes TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT
    )
    ''',
    '''
    CREATE TABLE IF NOT EXISTS room_bookings (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      branch_id INTEGER,
      room_id INTEGER NOT NULL,
      subscriber_id INTEGER,
      guest_name TEXT NOT NULL,
      guest_phone TEXT,
      guests INTEGER NOT NULL DEFAULT 1,
      check_in TEXT NOT NULL,
      check_out TEXT NOT NULL,
      rate REAL NOT NULL DEFAULT 0,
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
    'CREATE INDEX IF NOT EXISTS idx_room_bookings_room ON room_bookings(room_id, check_in)',
    'CREATE INDEX IF NOT EXISTS idx_room_bookings_dates ON room_bookings(check_in, check_out)',
  ];

  static Future<void> ensure(Database db) async {
    for (final sql in statements) {
      await db.execute(sql);
    }
  }
}
