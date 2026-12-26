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
import 'recipe_stock.dart';
import '../../services/security/current_actor.dart';
import '../../l10n/ui_strings.dart';

class OrderItemInput {
  const OrderItemInput({required this.productId, required this.quantity, this.note});

  final int productId;
  final double quantity;

  /// ملاحظة للمطبخ على الصنف.
  final String? note;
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
    String? deliveryAddress,
    String? deliveryPhone,
    double deliveryFee = 0,
    int? subscriberId,
    // تذكرة مطبخ بس (البوفيه في مكتبة المذاكرة): الحساب على فاتورة تانية.
    bool kitchenTicketOnly = false,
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
          'unit_price': kitchenTicketOnly ? 0.0 : product.sellPrice,
          'total': kitchenTicketOnly ? 0.0 : lineTotal,
          'kitchen_status': 'new',
          'kitchen_station': product.kitchenStation,
          if ((item.note ?? '').trim().isNotEmpty) 'item_note': item.note!.trim(),
        });
      }
      if (lines.isEmpty) throw const DataException('ORDER_EMPTY');
      final total = kitchenTicketOnly ? 0.0 : round2(subtotal + (deliveryFee > 0 ? deliveryFee : 0));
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
        'customer_name': cleanName.isEmpty ? tr('customer_default') : cleanName,
        'subtotal': total,
        'discount': 0.0,
        'tax_amount': 0.0,
        'total_amount': total,
        'paid_amount': 0.0,
        'remaining_amount': total,
        'payment_method': 'cash',
        // تذكرة المطبخ ما بتتحسبش في المبيعات (الحساب على تاب الطالب).
        'status': kitchenTicketOnly ? 'kitchen_ticket' : 'pending',
        'subscriber_id': subscriberId,
        'delivery_address': (deliveryAddress ?? '').trim().isEmpty ? null : deliveryAddress!.trim(),
        'delivery_phone': (deliveryPhone ?? '').trim().isEmpty ? null : deliveryPhone!.trim(),
        'delivery_fee': deliveryFee > 0 ? deliveryFee : 0,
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
      final wasTicket = previous?['status'] == 'kitchen_ticket';
      if (status == 'served' && !wasCompleted && !wasTicket) {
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
          if (await RecipeStock.hasRecipe(txn, productId)) {
            await RecipeStock.consume(
              txn,
              productId: productId,
              quantity: qty,
              branchId: branch,
              note: tr('note_order', <String, Object>{'n': invoice}),
              now: now,
            );
            continue;
          }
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
      // الفاتورة المدفوعة (من الكاشير) بتفضل مدفوعة وهي بتتحضر، وتذكرة البوفيه بتفضل تذكرة.
      final keepStatus = (wasCompleted || wasTicket) && status != 'cancelled';
      await txn.update(
        'sales',
        <String, Object?>{
          'order_status': status,
          if (!keepStatus) 'status': saleStatus,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: <Object?>[orderId],
      );
      // كل الأصناف بتمشي مع حالة الطلب.
      if (status == 'preparing' || status == 'ready' || status == 'served') {
        final itemStatus = status == 'preparing' ? 'preparing' : 'ready';
        await txn.rawUpdate(
          "UPDATE sale_items SET kitchen_status = ? WHERE sale_id = ? AND kitchen_status IS NOT NULL AND (kitchen_status <> 'ready' OR ? = 'ready')",
          <Object?>[itemStatus, orderId, itemStatus],
        );
      }
    });
    AppEvents.instance.notifyDataChanged('orders');
  }

  /// حالة صنف واحد في المطبخ (كل محطة بتجهز أصنافها). لما كل الأصناف تجهز
  /// الطلب كله بيبقى جاهز.
  Future<void> setItemKitchenStatus(int itemId, String status) async {
    if (!const <String>{'new', 'preparing', 'ready'}.contains(status)) throw const DataException('ORDER_BAD_STATUS');
    final rows = await _db.query('sale_items', columns: <String>['sale_id'], where: 'id = ?', whereArgs: <Object?>[itemId], limit: 1);
    if (rows.isEmpty) return;
    final saleId = parseIntOrNull(rows.first['sale_id'])!;
    await _db.update('sale_items', <String, Object?>{'kitchen_status': status}, where: 'id = ?', whereArgs: <Object?>[itemId]);
    final left = await _db.rawQuery(
      "SELECT COUNT(*) AS c FROM sale_items WHERE sale_id = ? AND kitchen_status IS NOT NULL AND kitchen_status <> 'ready'",
      <Object?>[saleId],
    );
    final order = await getOrder(saleId);
    if (order != null) {
      final pending = parseIntOrNull(left.first['c']) ?? 0;
      if (pending == 0 && order.orderStatus != 'ready') {
        await updateOrderStatus(saleId, 'ready');
        return;
      }
      if (status == 'preparing' && order.orderStatus == 'new') {
        await _db.update('sales', <String, Object?>{'order_status': 'preparing', 'updated_at': isoNow()}, where: 'id = ?', whereArgs: <Object?>[saleId]);
      }
    }
    AppEvents.instance.notifyDataChanged('orders');
  }

  /// طلبات التوصيل (المفتوحة أو بتاعة اليوم).
  Future<List<Sale>> deliveryOrders({int? branchId, DateTime? day}) async {
    final d = day ?? DateTime.now();
    final start = DateTime(d.year, d.month, d.day).toIso8601String();
    final end = DateTime(d.year, d.month, d.day).add(const Duration(days: 1)).toIso8601String();
    final where = <String>[
      'deleted_at IS NULL',
      "order_type = 'delivery'",
      "(order_status IN ('new','preparing','ready','out') OR (sale_date >= ? AND sale_date < ?))",
    ];
    final args = <Object?>[start, end];
    final effectiveBranch = BranchScope.effectiveBranchId(branchId);
    if (effectiveBranch != null) {
      where.add('(branch_id = ? OR branch_id IS NULL)');
      args.add(effectiveBranch);
    }
    final rows = await _db.query('sales', where: where.join(' AND '), whereArgs: args, orderBy: 'sale_date DESC', limit: 200);
    return rows.map(Sale.fromMap).toList();
  }

  /// المندوب خرج بالطلب، أو بيانات التوصيل اتعدلت.
  Future<void> setDelivery(int saleId, {String? driver, String? address, String? phone, bool outForDelivery = false}) async {
    String? clean(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();
    await _db.update(
      'sales',
      <String, Object?>{
        if (driver != null) 'delivery_driver': clean(driver),
        if (address != null) 'delivery_address': clean(address),
        if (phone != null) 'delivery_phone': clean(phone),
        if (outForDelivery) 'order_status': 'out',
        'updated_at': isoNow(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[saleId],
    );
    AppEvents.instance.notifyDataChanged('orders');
  }
}
