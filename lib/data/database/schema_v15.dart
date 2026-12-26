import 'package:sqflite/sqflite.dart';

/// إضافات المخطط للإصدار 15: تطبيق كامل للعيادة والمطعم ومكتبة المذاكرة.
/// - doctor_profiles: تخصص الطبيب وشيفته وسعر الكشف وحضوره.
/// - patient_profiles: بيانات المريض الأساسية (رقم الملف، النوع، تاريخ الميلاد، طريقة التسجيل).
/// - clinic_visits: النداء، الوجهة بعد الكشف (معمل خارجي، تحويل، تنويم).
/// - product_recipes: مكونات الوجبة اللي بتتخصم من المخزون (المطعم).
/// - sale_items.kitchen_status / sales.delivery_*: حالة كل صنف في المطبخ وطلبات التوصيل.
/// تُنفَّذ بـ IF NOT EXISTS وفحص الأعمدة عند كل فتح.
class SchemaV15 {
  SchemaV15._();

  static const List<String> statements = <String>[
    '''
    CREATE TABLE IF NOT EXISTS doctor_profiles (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      user_id INTEGER NOT NULL,
      display_name TEXT NOT NULL,
      specialty TEXT,
      room TEXT,
      shift_start TEXT,
      shift_end TEXT,
      work_days TEXT,
      consult_fee REAL NOT NULL DEFAULT 0,
      followup_fee REAL NOT NULL DEFAULT 0,
      checked_in_at TEXT,
      checked_out_at TEXT,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT
    )
    ''',
    'CREATE UNIQUE INDEX IF NOT EXISTS idx_doctor_profiles_user ON doctor_profiles(user_id)',
    '''
    CREATE TABLE IF NOT EXISTS patient_profiles (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      subscriber_id INTEGER NOT NULL,
      file_no TEXT NOT NULL,
      gender TEXT,
      birth_date TEXT,
      source TEXT NOT NULL DEFAULT 'walk_in',
      address TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT
    )
    ''',
    'CREATE UNIQUE INDEX IF NOT EXISTS idx_patient_profiles_subscriber ON patient_profiles(subscriber_id)',
    '''
    CREATE TABLE IF NOT EXISTS product_recipes (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      product_id INTEGER NOT NULL,
      ingredient_id INTEGER NOT NULL,
      quantity REAL NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_product_recipes_product ON product_recipes(product_id)',
  ];

  static const Map<String, List<String>> _columns = <String, List<String>>{
    'clinic_visits': <String>[
      'visit_type TEXT',
      'source TEXT',
      'called_at TEXT',
      'called_by TEXT',
      'disposition TEXT',
      'referral_to TEXT',
      'referral_note TEXT',
      'external_lab TEXT',
      'bed_label TEXT',
      'bed_rate REAL',
      'admitted_at TEXT',
      'discharged_at TEXT',
    ],
    'sale_items': <String>[
      'kitchen_status TEXT',
      'kitchen_station TEXT',
      'item_note TEXT',
    ],
    'products': <String>[
      // الصيدلية: الاسم العلمي والشكل والتركيز، عشان الطبيب يبحث ويفلتر.
      'generic_name TEXT',
      'dosage_form TEXT',
      'strength TEXT',
      // المطعم: الصنف بيروح لأنهي محطة في المطبخ.
      'kitchen_station TEXT',
      // مكتبة المذاكرة: نوع الخدمة (واي فاي، مشروبات، فطار).
      'service_kind TEXT',
      // المتجر الأونلاين: 1 = يظهر، 0 = مخفي، فاضي = حسب النوع (الأدوية مخفية).
      'online_visible INTEGER',
      // دواء بروشتة: ما بيتباعش أونلاين أبدًا من غير مراجعة روشتة.
      'requires_prescription INTEGER NOT NULL DEFAULT 0',
    ],
    'sales': <String>[
      'delivery_address TEXT',
      'delivery_phone TEXT',
      'delivery_driver TEXT',
      'delivery_fee REAL',
    ],
  };

  static Future<void> ensure(Database db) async {
    for (final sql in statements) {
      await db.execute(sql);
    }
    for (final entry in _columns.entries) {
      final info = await db.rawQuery('PRAGMA table_info(${entry.key})');
      if (info.isEmpty) continue;
      final existing = <String>{for (final row in info) '${row['name']}'};
      for (final column in entry.value) {
        final name = column.split(' ').first;
        if (!existing.contains(name)) {
          await db.execute('ALTER TABLE ${entry.key} ADD COLUMN $column');
        }
      }
    }
  }
}
