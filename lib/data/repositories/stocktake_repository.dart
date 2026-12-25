import 'package:sqflite/sqflite.dart';

import '../../models/stocktake.dart';
import '../../utils/type_parsers.dart';
import '../data_exception.dart';
import '../database/app_database.dart';
import 'product_repository.dart';
import '../../services/security/current_actor.dart';
import '../../l10n/ui_strings.dart';

/// الجرد بالباركود: لقطة مخزون، عد بالمسح، ثم ترحيل الفروقات للمخزون.
class StocktakeRepository {
  StocktakeRepository(this._appDatabase, this._productRepository);

  final AppDatabase _appDatabase;
  final ProductRepository _productRepository;

  Database get _db => _appDatabase.db;

  Future<List<Stocktake>> list({int? branchId}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (branchId != null) {
      where.add('(branch_id = ? OR branch_id IS NULL)');
      args.add(branchId);
    }
    final rows = await _db.query(
      'stocktakes',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args,
      orderBy: 'created_at DESC',
    );
    return rows.map(Stocktake.fromMap).toList();
  }

  Future<Stocktake?> get(int id) async {
    final rows = await _db.query('stocktakes', where: 'id = ?', whereArgs: <Object?>[id], limit: 1);
    if (rows.isEmpty) return null;
    return Stocktake.fromMap(rows.first);
  }

  Future<Stocktake> create({
    required String name,
    int? branchId,
    String? notes,
  }) async {
    if (name.trim().isEmpty) throw const DataException('err_stocktake_name_required');
    final now = DateTime.now();
    final iso = now.toIso8601String();
    return _db.transaction<Stocktake>((txn) async {
      final id = await txn.insert('stocktakes', <String, Object?>{
        ...CurrentActor.columns,
        'name': name.trim(),
        'branch_id': branchId,
        'status': 'open',
        'notes': notes?.trim(),
        'created_at': iso,
        'updated_at': iso,
      });
      List<Map<String, Object?>> rows;
      if (branchId != null) {
        rows = await txn.rawQuery(
          'SELECT p.id AS id, p.name AS name, COALESCE(ps.quantity, 0) AS qty '
          'FROM products p LEFT JOIN product_stock ps ON ps.product_id = p.id AND ps.branch_id = ? '
          'WHERE p.deleted_at IS NULL',
          <Object?>[branchId],
        );
      } else {
        rows = await txn.rawQuery(
          'SELECT id, name, stock AS qty FROM products WHERE deleted_at IS NULL',
        );
      }
      for (final row in rows) {
        await txn.insert('stocktake_items', <String, Object?>{
          'stocktake_id': id,
          'product_id': parseInteger(row['id']),
          'product_name': (row['name'] as String?) ?? '',
          'expected_qty': parseDouble(row['qty']),
          'counted_qty': 0,
          'created_at': iso,
          'updated_at': iso,
        });
      }
      return Stocktake(
        id: id,
        name: name.trim(),
        branchId: branchId,
        status: 'open',
        notes: notes?.trim(),
        createdAt: now,
        updatedAt: now,
      );
    });
  }

  Future<List<StocktakeItem>> items(int stocktakeId) async {
    final rows = await _db.rawQuery(
      'SELECT si.*, p.barcode AS barcode, p.unit AS unit FROM stocktake_items si '
      'LEFT JOIN products p ON p.id = si.product_id '
      'WHERE si.stocktake_id = ? ORDER BY si.product_name ASC',
      <Object?>[stocktakeId],
    );
    return rows.map(StocktakeItem.fromMap).toList();
  }

  Future<int> countedItems(int stocktakeId) async {
    final rows = await _db.rawQuery(
      'SELECT COUNT(*) AS c FROM stocktake_items WHERE stocktake_id = ? AND counted_qty > 0',
      <Object?>[stocktakeId],
    );
    return parseInteger(rows.first['c']);
  }

  Future<StocktakeItem?> findByBarcode(int stocktakeId, String barcode) async {
    final value = barcode.trim();
    if (value.isEmpty) return null;
    final rows = await _db.rawQuery(
      'SELECT si.*, p.barcode AS barcode, p.unit AS unit FROM stocktake_items si '
      'INNER JOIN products p ON p.id = si.product_id '
      'WHERE si.stocktake_id = ? AND p.barcode = ? LIMIT 1',
      <Object?>[stocktakeId, value],
    );
    if (rows.isEmpty) return null;
    return StocktakeItem.fromMap(rows.first);
  }

  Future<void> setCount(int stocktakeId, int productId, double counted) async {
    await _db.update(
      'stocktake_items',
      <String, Object?>{
        'counted_qty': counted < 0 ? 0 : counted,
        'updated_at': isoNow(),
      },
      where: 'stocktake_id = ? AND product_id = ?',
      whereArgs: <Object?>[stocktakeId, productId],
    );
  }

  Future<void> incrementCount(int stocktakeId, int productId, double delta) async {
    final rows = await _db.query(
      'stocktake_items',
      columns: <String>['counted_qty'],
      where: 'stocktake_id = ? AND product_id = ?',
      whereArgs: <Object?>[stocktakeId, productId],
      limit: 1,
    );
    if (rows.isEmpty) return;
    final current = parseDouble(rows.first['counted_qty']);
    final next = current + delta;
    await setCount(stocktakeId, productId, next < 0 ? 0 : next);
  }

  /// ترحيل الجرد: يعدّل مخزون كل صنف اختلف عدّه ويحدّث حالة الجرد.
  Future<Stocktake?> complete(int id) async {
    final take = await get(id);
    if (take == null) throw const DataException('err_stocktake_not_found');
    if (!take.isOpen) return take;
    final list = await items(id);
    for (final item in list) {
      final diff = item.countedQty - item.expectedQty;
      if (diff == 0) continue;
      try {
        await _productRepository.adjustStock(
          productId: item.productId,
          type: 'stocktake',
          quantity: diff,
          notes: tr('note_stocktake', <String, Object>{'name': take.name}),
          branchId: take.branchId,
        );
      } catch (_) {
        // صنف محذوف أو غير موجود: نتجاهله ونكمل الباقي.
      }
    }
    final now = DateTime.now().toIso8601String();
    await _db.update(
      'stocktakes',
      <String, Object?>{
        'status': 'completed',
        'completed_at': now,
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    return get(id);
  }

  Future<void> cancel(int id) async {
    final now = DateTime.now().toIso8601String();
    await _db.update(
      'stocktakes',
      <String, Object?>{'status': 'cancelled', 'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }
}
