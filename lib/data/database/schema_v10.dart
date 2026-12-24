import 'package:sqflite/sqflite.dart';

/// إضافات المخطط للإصدار 10 (نقطة البيع الحديثة):
/// - المنتجات: إعفاء من الضريبة (products.tax_exempt) وكود الرف (products.shelf_code).
/// - الفواتير: مفتاح منع تكرار البيع (sales.idempotency_key)، المبلغ المستلم
///   (sales.tendered_amount) والفكة (sales.change_amount).
/// - بنود الفاتورة: خصم البند بالمبلغ (sale_items.discount) والنسبة
///   (sale_items.discount_percent).
/// تُنفَّذ بفحص الأعمدة عند كل فتح لتعمل على القواعد القديمة والجديدة.
class SchemaV10 {
  SchemaV10._();

  static Future<void> ensure(Database db) async {
    await _addColumnIfMissing(db, 'products', 'tax_exempt', 'INTEGER NOT NULL DEFAULT 0');
    await _addColumnIfMissing(db, 'products', 'shelf_code', 'TEXT');
    await _addColumnIfMissing(db, 'sales', 'idempotency_key', 'TEXT');
    await _addColumnIfMissing(db, 'sales', 'tendered_amount', 'REAL NOT NULL DEFAULT 0');
    await _addColumnIfMissing(db, 'sales', 'change_amount', 'REAL NOT NULL DEFAULT 0');
    await _addColumnIfMissing(db, 'sale_items', 'discount', 'REAL NOT NULL DEFAULT 0');
    await _addColumnIfMissing(db, 'sale_items', 'discount_percent', 'REAL NOT NULL DEFAULT 0');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_products_shelf ON products(shelf_code)');
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_sales_idempotency ON sales(idempotency_key)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_inventory_movements_branch ON inventory_movements(branch_id)',
    );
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
}
