import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import '../../models/models.dart';
import '../../services/analytics/money_math.dart';
import '../../state/app_events.dart';
import '../../utils/formatters.dart';
import '../../services/security/branch_scope.dart';
import '../../utils/type_parsers.dart';
import '../data_exception.dart';
import '../database/app_database.dart';
import 'product_repository.dart';
import '../../services/security/current_actor.dart';
import '../../l10n/ui_strings.dart';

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

  Future<Sale> createCustomerOrder({
    int? tableId,
    int? branchId,
    String? customerName,
    String? notes,
    required List<OrderItemInput> items,
    String orderType = 'dine_in',
  }) async {
    if (items.isEmpty) throw const DataException('ORDER_EMPTY');
    final scopedBranchId = BranchScope.resolveWritableBranch(branchId);
    final nowDate = DateTime.now();
    final now = nowDate.toIso8601String();
    final order = await _db.transaction<Sale>((txn) async {
      final resolvedBranch = scopedBranchId ?? await ProductRepository.defaultBranchId(txn);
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
        final lineTotal = round2(product.sellPrice * item.quantity);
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
      final total = round2(subtotal);
      final countRows = await txn.rawQuery('SELECT COALESCE(MAX(id), 0) AS c FROM sales');
      final nextNumber = ((countRows.first['c'] as int?) ?? 0) + 1;
      final stamp = '${nowDate.year}'
          '${nowDate.month.toString().padLeft(2, '0')}'
          '${nowDate.day.toString().padLeft(2, '0')}';
      final invoiceNumber = 'ORD-$stamp-${nextNumber.toString().padLeft(4, '0')}';
      final cleanName = (customerName ?? '').trim();
      final cleanNotes = (notes ?? '').trim();
      final saleId = await txn.insert('sales', <String, Object?>{
        ...CurrentActor.columns,
        'invoice_number': invoiceNumber,
        'subscriber_id': null,
        'customer_name': cleanName.isEmpty ? tr('customer_default') : cleanName,
        'subtotal': total,
        'discount': 0.0,
        'tax_amount': 0.0,
        'total_amount': total,
        'paid_amount': 0.0,
        'remaining_amount': total,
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
      final rows = await txn.query('sales', where: 'id = ?', whereArgs: <Object?>[saleId], limit: 1);
      return Sale.fromMap(rows.first);
    });
    AppEvents.instance.notifyDataChanged('orders');
    return order;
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
    if (activeOnly) where.add("order_status IN ('new', 'preparing', 'ready')");
    final effectiveBranch = BranchScope.effectiveBranchId(branchId);
    if (effectiveBranch != null) {
      where.add('(branch_id = ? OR branch_id IS NULL)');
      args.add(effectiveBranch);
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
    await _db.transaction<void>((txn) async {
      final prevRows = await txn.query(
        'sales',
        columns: <String>['order_status', 'status', 'invoice_number', 'branch_id'],
        where: 'id = ?',
        whereArgs: <Object?>[orderId],
        limit: 1,
      );
      final previous = prevRows.isEmpty ? null : prevRows.first;
      final wasCompleted = previous?['status'] == 'completed';
      if (status == 'served' && !wasCompleted) {
        final items = await txn.query(
          'sale_items',
          where: 'sale_id = ?',
          whereArgs: <Object?>[orderId],
        );
        final invoice = (previous?['invoice_number'] as String?) ?? '#$orderId';
        for (final row in items) {
          final productId = parseIntOrNull(row['product_id']);
          final qty = parseDouble(row['quantity']);
          if (productId == null || qty <= 0) continue;
          final branch = parseIntOrNull(previous?['branch_id']) ??
              await ProductRepository.defaultBranchId(txn);
          final stockRows = await txn.query(
            'product_stock',
            columns: <String>['quantity'],
            where: 'product_id = ? AND branch_id = ?',
            whereArgs: <Object?>[productId, branch],
            limit: 1,
          );
          final oldStock = stockRows.isEmpty ? 0.0 : parseDouble(stockRows.first['quantity']);
          final newStock = math.max(0.0, oldStock - qty);
          if (stockRows.isEmpty) {
            await txn.insert('product_stock', <String, Object?>{
              'product_id': productId,
              'branch_id': branch,
              'quantity': newStock,
              'updated_at': now,
            });
          } else {
            await txn.update(
              'product_stock',
              <String, Object?>{'quantity': newStock, 'updated_at': now},
              where: 'product_id = ? AND branch_id = ?',
              whereArgs: <Object?>[productId, branch],
            );
          }
          final totalRows = await txn.rawQuery(
            'SELECT COALESCE(SUM(quantity), 0) AS total FROM product_stock WHERE product_id = ?',
            <Object?>[productId],
          );
          await txn.update(
            'products',
            <String, Object?>{'stock': parseDouble(totalRows.first['total']), 'updated_at': now},
            where: 'id = ?',
            whereArgs: <Object?>[productId],
          );
          final batches = await txn.query(
            'product_batches',
            where: 'product_id = ? AND (branch_id = ? OR branch_id IS NULL) AND quantity > 0',
            whereArgs: <Object?>[productId, branch],
            orderBy: 'expiry_date IS NULL, expiry_date ASC, id ASC',
          );
          var remaining = qty;
          for (final b in batches) {
            if (remaining <= 0) break;
            final available = parseDouble(b['quantity']);
            final take = math.min(available, remaining);
            final left = available - take;
            await txn.update(
              'product_batches',
              <String, Object?>{'quantity': left < 0.0001 ? 0.0 : left, 'updated_at': now},
              where: 'id = ?',
              whereArgs: <Object?>[b['id']],
            );
            remaining -= take;
          }
          await txn.insert('inventory_movements', <String, Object?>{
            ...CurrentActor.columns,
            'product_id': productId,
            'type': 'sale',
            'quantity': -qty,
            'old_stock': oldStock,
            'new_stock': newStock,
            'cost': 0,
            'notes': tr('note_order', <String, Object>{'n': invoice}),
            'branch_id': branch,
            'created_at': now,
          });
        }
      }
      await txn.update(
        'sales',
        <String, Object?>{'order_status': status, 'status': saleStatus, 'updated_at': now},
        where: 'id = ?',
        whereArgs: <Object?>[orderId],
      );
    });
    AppEvents.instance.notifyDataChanged('orders');
  }
}
