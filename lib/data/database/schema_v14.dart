import 'package:sqflite/sqflite.dart';

/// إضافات المخطط للإصدار 14: مسار المريض في العيادة.
/// - clinic_visits: الطابور ومحطة المريض الحالية (بدون أي تفاصيل طبية).
/// - medical_records: الشكوى والتشخيص والعلامات الحيوية (صلاحية الملف الطبي).
/// - prescription_items: بنود الروشتة والكمية المصروفة.
/// - lab_orders: الفحوصات المطلوبة ونتائجها.
/// - appointments.reminded_at: وقت إرسال تذكير الموعد للمريض.
class SchemaV14 {
  SchemaV14._();

  static const List<String> statements = <String>[
    '''
    CREATE TABLE IF NOT EXISTS clinic_visits (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      branch_id INTEGER,
      ticket INTEGER NOT NULL,
      visit_day TEXT NOT NULL,
      subscriber_id INTEGER,
      patient_name TEXT NOT NULL,
      patient_phone TEXT,
      doctor_id INTEGER,
      doctor_name TEXT,
      appointment_id INTEGER,
      booked_at TEXT,
      arrived_at TEXT NOT NULL,
      station TEXT NOT NULL DEFAULT 'doctor',
      state TEXT NOT NULL DEFAULT 'waiting',
      station_since TEXT NOT NULL,
      urgent INTEGER NOT NULL DEFAULT 0,
      is_return INTEGER NOT NULL DEFAULT 0,
      results_to_doctor INTEGER NOT NULL DEFAULT 0,
      consult_fee REAL NOT NULL DEFAULT 0,
      sale_id INTEGER,
      finished_at TEXT,
      user_id INTEGER,
      user_name TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_clinic_visits_station ON clinic_visits(station, state)',
    'CREATE INDEX IF NOT EXISTS idx_clinic_visits_day ON clinic_visits(visit_day)',
    'CREATE INDEX IF NOT EXISTS idx_clinic_visits_patient ON clinic_visits(subscriber_id)',
    '''
    CREATE TABLE IF NOT EXISTS medical_records (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      visit_id INTEGER NOT NULL,
      subscriber_id INTEGER,
      doctor_id INTEGER,
      doctor_name TEXT,
      complaint TEXT,
      diagnosis TEXT,
      notes TEXT,
      vitals TEXT,
      user_id INTEGER,
      user_name TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_medical_records_visit ON medical_records(visit_id)',
    'CREATE INDEX IF NOT EXISTS idx_medical_records_patient ON medical_records(subscriber_id)',
    '''
    CREATE TABLE IF NOT EXISTS prescription_items (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      visit_id INTEGER NOT NULL,
      product_id INTEGER,
      drug_name TEXT NOT NULL,
      dose TEXT,
      frequency TEXT,
      duration TEXT,
      quantity REAL NOT NULL DEFAULT 1,
      instructions TEXT,
      dispensed_qty REAL NOT NULL DEFAULT 0,
      dispensed_at TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_prescription_items_visit ON prescription_items(visit_id)',
    '''
    CREATE TABLE IF NOT EXISTS lab_orders (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      visit_id INTEGER NOT NULL,
      product_id INTEGER,
      test_name TEXT NOT NULL,
      price REAL NOT NULL DEFAULT 0,
      result TEXT,
      result_at TEXT,
      printed_at TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_lab_orders_visit ON lab_orders(visit_id)',
  ];

  static Future<void> ensure(Database db) async {
    for (final sql in statements) {
      await db.execute(sql);
    }
    final columns = await db.rawQuery('PRAGMA table_info(appointments)');
    if (columns.isNotEmpty && !columns.any((row) => row['name'] == 'reminded_at')) {
      await db.execute('ALTER TABLE appointments ADD COLUMN reminded_at TEXT');
    }
  }
}
