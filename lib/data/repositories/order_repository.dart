import 'package:sqflite/sqflite.dart';

import '../../models/models.dart';
import '../../utils/type_parsers.dart';
import '../data_exception.dart';
import '../database/app_database.dart';
import 'product_repository.dart';

/// بند طلب داخل منيو الشبكة المحلية.
class OrderItemInput {
  const OrderItemInput({required this.productId, required this.quantity});

  final int productId;
  final double quantity;
}

/// طلبات الزبائن من الشبكة المحلية: إنشاء، قراءة، تغيير حالة.
class OrderRepository {
  OrderRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  /// ينشئ طلب زبون (order_status = new) بالسعر المحسوب من قاعدة البيانات.
  Future<Sale> createCustomerOrder({
    int? tableId,
    int? branchId,
    String? customerName,
    String? notes,
    required List<OrderItemInput> items,
    String orderType = 'dine_in',
  }) async {
    if (items.isEmpty) throw const DataException('ORDER_EMPTY');
    final nowDate = DateTime.now();
    final now = nowDate.toIso8601String();
    return _db.transaction<Sale>((txn) async {
      final resolvedBranch = branchId ?? await ProductRepository.defaultBranchId(txn);
      final lines = <Map<String, Object?>>[];
      var subtotal = 0.0;
      for (final item in items) {
        if (item.quantity <= 0) continue;
        final rows = await txn.query(
          'products',
          where: 'id = ? AND deleted_at IS NULL',
          whereArgs: <Object?>[item.productId],
          limit: 1,
        );
        if (rows.isEmpty) continue;
        final product = Product.fromMap(rows.first);
        final lineTotal = product.sellPrice * item.quantity;
        subtotal += lineTotal;
        lines.add(<String, Object?>{
          'product_id': product.id,
          'product_name': product.name,
          'quantity': item.quantity,
          'unit_price': product.sellPrice,
          'total': lineTotal,
        });
      }
      if (lines.isEmpty) throw const DataException('ORDER_EMPTY');
      final countRows = await txn.rawQuery('SELECT COALESCE(MAX(id), 0) AS c FROM sales');
      final nextNumber = ((countRows.first['c'] as int?) ?? 0) + 1;
      final stamp = '${nowDate.year}'
          '${nowDate.month.toString().padLeft(2, '0')}'
          '${nowDate.day.toString().padLeft(2, '0')}';
      final invoiceNumber = 'ORD-$stamp-${nextNumber.toString().padLeft(4, '0')}';
      final cleanName = (customerName ?? '').trim();
      final cleanNotes = (notes ?? '').trim();
      final saleId = await txn.insert('sales', '<String, Object?>{' ); // placeholder
      // NOTE: replaced below by exact content
      return Sale.fromMap(<String, Object?>{}.cast());
    });
  }
}
