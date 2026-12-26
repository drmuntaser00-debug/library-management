import 'package:sqflite/sqflite.dart';

/// ينشئ مشغلات (triggers) على كل جداول البيانات حتى تُسجّل كل إضافة/تعديل/حذف
/// تلقائياً في جدول sync_outbox بدون تعديل أي مستودع. آمنة ومتكررة (IF NOT EXISTS).
class SyncTriggers {
  SyncTriggers._();

  static const List<String> tables = <String>[
    'branches',
    'subscription_plans',
    'users',
    'employees',
    'subscribers',
    'subscriptions',
    'products',
    'product_stock',
    'product_batches',
    'restaurant_tables',
    'inventory_movements',
    'sales',
    'sale_items',
    'payments',
    'debts',
    'appointments',
    'work_orders',
    'work_order_items',
    'hotel_rooms',
    'room_bookings',
    'clinic_visits',
    'medical_records',
    'prescription_items',
    'lab_orders',
    'doctor_profiles',
    'patient_profiles',
    'product_recipes',
  ];

  static Future<void> ensure(DatabaseExecutor db) async {
    for (final table in tables) {
      await db.execute('''
        CREATE TRIGGER IF NOT EXISTS trg_sync_${table}_insert
        AFTER INSERT ON $table
        BEGIN
          INSERT INTO sync_outbox (entity, entity_id, operation, payload, created_at)
          VALUES ('$table', CAST(NEW.id AS TEXT), 'upsert', NULL, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'));
        END
      ''');
      await db.execute('''
        CREATE TRIGGER IF NOT EXISTS trg_sync_${table}_update
        AFTER UPDATE ON $table
        BEGIN
          INSERT INTO sync_outbox (entity, entity_id, operation, payload, created_at)
          VALUES ('$table', CAST(NEW.id AS TEXT), 'upsert', NULL, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'));
        END
      ''');
      await db.execute('''
        CREATE TRIGGER IF NOT EXISTS trg_sync_${table}_delete
        AFTER DELETE ON $table
        BEGIN
          INSERT INTO sync_outbox (entity, entity_id, operation, payload, created_at)
          VALUES ('$table', CAST(OLD.id AS TEXT), 'delete', NULL, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'));
        END
      ''');
    }
  }
}
