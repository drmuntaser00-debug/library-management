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
      final saleId = await txn.insert('sales', <String, Object?>{
        'invoice_number': invoiceNumber,
        'subscriber_id': null,
        'customer_name': cleanName.isEmpty ? 'عميل' : cleanName,
        'subtotal': subtotal,
        'discount': 0.0,
        'tax_amount': 0.0,
        'total_amount': subtotal,
        'paid_amount': 0.0,
        'remaining_amount': subtotal,
        'payment_method': 'cash',
        'status': 'pending',
        'table_id': tableId,
        'order_type': orderType,
        'order_status': 'new',
        'notes': cleanNotes.isEmpty ? null : cleanNotes,
        'sale_date': now,
        'branch_id': resolvedBranch,
        'created_at': now,
        'updated_at': now,
      });
      for (final line in lines) {
        await txn.insert('sale_items', <String, Object?>{
          ...line,
          'sale_id': saleId,
          'created_at': now,
        });
      }
      final rows = await txn.query(
        'sales',
        where: 'id = ?',
        whereArgs: <Object?>[saleId],
        limit: 1,
      );
      return Sale.fromMap(rows.first);
    });
  }

  Future<Sale?> getOrder(int id) async {
    final rows = await _db.query(
      'sales',
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Sale.fromMap(rows.first);
  }

  Future<List<SaleItem>> itemsForOrder(int orderId) async {
    final rows = await _db.query(
      'sale_items',
      where: 'sale_id = ?',
      whereArgs: <Object?>[orderId],
      orderBy: 'id ASC',
    );
    return rows.map(SaleItem.fromMap).toList();
  }

  Future<List<Sale>> listOrders({
    int? branchId,
    bool activeOnly = false,
    int limit = 100,
  }) async {
    final where = <String>['deleted_at IS NULL'];
    final args = <Object?>[];
    if (activeOnly) {
      where.add("order_status IN ('new', 'preparing', 'ready')");
    }
    if (branchId != null) {
      where.add('(branch_id = ? OR branch_id IS NULL)');
      args.add(branchId);
    }
    final rows = await _db.query(
      'sales',
      where: where.join(' AND '),
      whereArgs: args,
      orderBy: 'sale_date DESC',
      limit: limit,
    );
    return rows.map(Sale.fromMap).toList();
  }

  Future<void> updateOrderStatus(int orderId, String status) async {
    final now = isoNow();
    final saleStatus = status == 'cancelled'
        ? 'cancelled'
        : (status == 'served' ? 'completed' : 'pending');
    await _db.update(
      'sales',
      <String, Object?>{'order_status': status, 'status': saleStatus, 'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[orderId],
    );
  }
}
