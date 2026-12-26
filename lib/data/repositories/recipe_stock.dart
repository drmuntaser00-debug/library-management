import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import '../../services/security/current_actor.dart';
import '../../utils/type_parsers.dart';

/// مكون في وصفة وجبة.
class RecipeLine {
  const RecipeLine({required this.ingredientId, required this.quantity, this.ingredientName = '', this.unit = ''});

  final int ingredientId;

  /// الكمية من المكون لكل وجبة واحدة.
  final double quantity;
  final String ingredientName;
  final String unit;
}

/// خصم مكونات الوجبة من المخزون لما تتباع (المطعم والبوفيه).
/// الوجبة نفسها ما ليهاش مخزون: بتتعمل عند الطلب، والمكونات هي اللي بتقل.
class RecipeStock {
  RecipeStock._();

  static Future<bool> hasRecipe(DatabaseExecutor db, int productId) async {
    final rows = await db.rawQuery(
      'SELECT 1 FROM product_recipes WHERE product_id = ? AND deleted_at IS NULL LIMIT 1',
      <Object?>[productId],
    );
    return rows.isNotEmpty;
  }

  static Future<List<RecipeLine>> lines(DatabaseExecutor db, int productId) async {
    final rows = await db.rawQuery(
      'SELECT r.ingredient_id, r.quantity, p.name, p.unit FROM product_recipes r '
      'LEFT JOIN products p ON p.id = r.ingredient_id '
      'WHERE r.product_id = ? AND r.deleted_at IS NULL ORDER BY r.id',
      <Object?>[productId],
    );
    return <RecipeLine>[
      for (final r in rows)
        RecipeLine(
          ingredientId: parseIntOrNull(r['ingredient_id']) ?? 0,
          quantity: parseDouble(r['quantity']),
          ingredientName: (r['name'] as String?) ?? '',
          unit: (r['unit'] as String?) ?? '',
        ),
    ];
  }

  /// بيخصم مكونات [quantity] وجبة. المخزون ما بينزلش تحت الصفر، والبيع
  /// ما بيتوقفش لو مكون ناقص (الجرد بيصحح الفرق).
  static Future<void> consume(
    DatabaseExecutor txn, {
    required int productId,
    required double quantity,
    required int branchId,
    required String note,
    required String now,
  }) async {
    for (final line in await lines(txn, productId)) {
      final need = line.quantity * quantity;
      if (need <= 0 || line.ingredientId <= 0) continue;
      final stockRows = await txn.query(
        'product_stock',
        columns: <String>['quantity'],
        where: 'product_id = ? AND branch_id = ?',
        whereArgs: <Object?>[line.ingredientId, branchId],
        limit: 1,
      );
      final oldStock = stockRows.isEmpty ? 0.0 : parseDouble(stockRows.first['quantity']);
      final newStock = math.max(0.0, oldStock - need);
      if (stockRows.isEmpty) {
        await txn.insert('product_stock', <String, Object?>{
          'product_id': line.ingredientId,
          'branch_id': branchId,
          'quantity': newStock,
          'updated_at': now,
        });
      } else {
        await txn.update(
          'product_stock',
          <String, Object?>{'quantity': newStock, 'updated_at': now},
          where: 'product_id = ? AND branch_id = ?',
          whereArgs: <Object?>[line.ingredientId, branchId],
        );
      }
      final total = await txn.rawQuery(
        'SELECT COALESCE(SUM(quantity), 0) AS t FROM product_stock WHERE product_id = ?',
        <Object?>[line.ingredientId],
      );
      await txn.update(
        'products',
        <String, Object?>{'stock': parseDouble(total.first['t']), 'updated_at': now},
        where: 'id = ?',
        whereArgs: <Object?>[line.ingredientId],
      );
      await txn.insert('inventory_movements', <String, Object?>{
        ...CurrentActor.columns,
        'product_id': line.ingredientId,
        'type': 'sale',
        'quantity': -need,
        'old_stock': oldStock,
        'new_stock': newStock,
        'cost': 0,
        'notes': note,
        'branch_id': branchId,
        'created_at': now,
      });
    }
  }

  /// يحفظ وصفة الوجبة (بيستبدل القديمة).
  static Future<void> save(Database db, int productId, List<RecipeLine> lines) async {
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      await txn.update('product_recipes', <String, Object?>{'deleted_at': now, 'updated_at': now},
          where: 'product_id = ? AND deleted_at IS NULL', whereArgs: <Object?>[productId]);
      for (final l in lines) {
        if (l.ingredientId <= 0 || l.quantity <= 0 || l.ingredientId == productId) continue;
        await txn.insert('product_recipes', <String, Object?>{
          'product_id': productId,
          'ingredient_id': l.ingredientId,
          'quantity': l.quantity,
          'created_at': now,
          'updated_at': now,
        });
      }
    });
  }
}
