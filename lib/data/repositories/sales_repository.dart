import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import '../../models/models.dart';
import '../../services/analytics/money_math.dart';
import '../../services/analytics/sale_math.dart';
import '../../services/security/branch_scope.dart';
import '../../state/app_events.dart';
import '../../utils/formatters.dart';
import '../../utils/type_parsers.dart';
import '../data_exception.dart';
import '../database/id_ranges.dart';
import '../database/app_database.dart';
import '../database/id_ranges.dart';
import 'product_repository.dart';
import 'recipe_stock.dart';
import '../../services/security/current_actor.dart';
import '../../l10n/ui_strings.dart';

class SalesRepository {
  SalesRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  Future<Sale> createSale({
    int? subscriberId,
    String? customerName,
    required List<SaleItemDraft> items,
    double discount = 0,
    double taxRate = 0,
    bool includeTax = true,
    String paymentMethod = 'cash',
    required double paidAmount,
    String? notes,
    DateTime? saleDate,
    int? branchId,
    int? tableId,
    String orderType = 'dine_in',
    String? idempotencyKey,
    bool sendToKitchen = false,
    String? deliveryAddress,
    String? deliveryPhone,
    String? deliveryDriver,
    double deliveryFee = 0,
  }) async {
    if (items.isEmpty) throw const DataException('err_cart_empty');
    if (deliveryFee < 0) throw const DataException('err_price_negative');
    String? cleanText(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();
    for (final item in items) {
      if (item.quantity <= 0) throw const DataException('err_qty_positive');
      if (item.unitPrice < 0) throw const DataException('err_price_negative');
    }
    if (paymentMethod == 'credit' && subscriberId == null) {
      throw const DataException('err_credit_needs_subscriber');
    }
    // نطاق الفرع: غير المدير العام لا يبيع في فرع آخر، ويُثبَّت على فرعه.
    final scopedBranchId = BranchScope.resolveWritableBranch(branchId);

    final nowDate = saleDate ?? DateTime.now();
    final now = nowDate.toIso8601String();
    final cleanKey = (idempotencyKey == null || idempotencyKey.trim().isEmpty)
        ? null
        : idempotencyKey.trim();

    final sale = await _db.transaction<Sale>((txn) async {
      // منع تكرار البيع: لو نفس المسودة أُرسلت تاني بنفس المفتاح نرجّع الفاتورة
      // المحفوظة كما هي بدون خصم مخزون أو تسجيل دفعة جديدة.
      if (cleanKey != null) {
        final existing = await txn.query(
          'sales',
          where: 'idempotency_key = ? AND deleted_at IS NULL',
          whereArgs: <Object?>[cleanKey],
          limit: 1,
        );
        if (existing.isNotEmpty) {
          return Sale.fromMap(existing.first);
        }
      }
      Subscriber? subscriber;
      if (subscriberId != null) {
        final rows = await txn.query(
          'subscribers',
          where: 'id = ? AND deleted_at IS NULL',
          whereArgs: <Object?>[subscriberId],
          limit: 1,
        );
        if (rows.isEmpty) throw const DataException('err_subscriber_not_found');
        subscriber = Subscriber.fromMap(rows.first);
      }

      final requiredByProduct = <int, double>{};
      for (final item in items) {
        if (item.isService) continue;
        requiredByProduct[item.productId] =
            (requiredByProduct[item.productId] ?? 0) + item.quantity;
      }

      final productsById = <int, Product>{};
      final branchByProduct = <int, int>{};
      final availableByProduct = <int, double>{};
      // أصناف الخدمات (وحدة «خدمة» أو «اشتراك») بتتباع من غير مخزون.
      final serviceProducts = <int>{};
      final recipeProducts = <int>{};
      for (final productId in requiredByProduct.keys) {
        final rows = await txn.query(
          'products',
          where: 'id = ? AND deleted_at IS NULL',
          whereArgs: <Object?>[productId],
          limit: 1,
        );
        if (rows.isEmpty) {
          final requested = items.firstWhere((i) => i.productId == productId);
          throw DataException('err_product_missing_named', <String, Object>{'name': requested.productName});
        }
        final product = Product.fromMap(rows.first);
        final itemBranch = scopedBranchId ?? product.branchId ?? await ProductRepository.defaultBranchId(txn);
        if (SaleItemDraft.serviceUnits.contains(product.unit.trim()) || (product.serviceKind ?? '').trim().isNotEmpty) {
          serviceProducts.add(productId);
          productsById[productId] = product;
          branchByProduct[productId] = itemBranch;
          continue;
        }
        // الوجبة اللي ليها وصفة بتتعمل عند الطلب: المكونات هي اللي بتتخصم.
        if (await RecipeStock.hasRecipe(txn, productId)) {
          recipeProducts.add(productId);
          productsById[productId] = product;
          branchByProduct[productId] = itemBranch;
          continue;
        }
        final available = await _stockInTxn(txn, productId, itemBranch, fallback: product.stock);
        if (available < requiredByProduct[productId]!) {
          throw DataException('err_branch_stock_short', <String, Object>{'name': product.name});
        }
        productsById[productId] = product;
        branchByProduct[productId] = itemBranch;
        availableByProduct[productId] = available;
      }

      // البنود المعفاة من الضريبة لا تُحسب عليها ضريبة (حسب علم المنتج في قاعدة البيانات).
      final exemptLineTotals = items
          .where((item) => productsById[item.productId]?.taxExempt ?? false)
          .map((item) => item.total);
      final totals = computeSaleTotals(
        lineTotals: items.map((e) => e.total),
        discount: discount,
        taxRate: taxRate,
        includeTax: includeTax,
        paidAmount: paidAmount,
        exemptLineTotals: exemptLineTotals,
      );
      final subtotal = totals.subtotal;
      final safeDiscount = totals.discount;
      final taxAmount = totals.taxAmount;
      final total = totals.total;
      final safePaid = totals.paidAmount;
      final remaining = totals.remainingAmount;
      final tendered = (paidAmount.isFinite && paidAmount > 0) ? round2(paidAmount) : 0.0;
      final changeAmount = totals.change;

      // كل جهاز بيرقّم فواتيره في نطاقه، والرقم فيه خانة الجهاز عشان ما يتكررش.
      final idSlot = await IdRanges.currentSlot(txn);
      final nextNumber = (await IdRanges.localMax(txn, 'sales', idSlot)) + 1;
      final stamp = '${nowDate.year}'
          '${nowDate.month.toString().padLeft(2, '0')}'
          '${nowDate.day.toString().padLeft(2, '0')}';
      final serial = nextNumber.toString().padLeft(4, '0');
      final invoiceNumber =
          idSlot == 0 ? 'INV-$stamp-$serial' : 'INV-$stamp-D$idSlot-$serial';
      final resolvedCustomer = (customerName == null || customerName.trim().isEmpty)
          ? (subscriber?.name ?? tr('customer_cash'))
          : customerName.trim();
      final resolvedBranchId = scopedBranchId ??
          (branchByProduct.values.isNotEmpty ? branchByProduct.values.first : null);

      final saleId = await txn.insert('sales', <String, Object?>{
        ...CurrentActor.columns,
        'invoice_number': invoiceNumber,
        'subscriber_id': subscriberId,
        'customer_name': resolvedCustomer,
        'subtotal': subtotal,
        'discount': safeDiscount,
        'tax_amount': taxAmount,
        'total_amount': total,
        'paid_amount': safePaid,
        'remaining_amount': remaining,
        'tendered_amount': tendered,
        'change_amount': changeAmount,
        'idempotency_key': cleanKey,
        'payment_method': paymentMethod,
        'status': 'completed',
        'table_id': tableId,
        'order_type': orderType,
        // المطعم: الفاتورة المدفوعة بتروح للمطبخ كطلب جديد.
        'order_status': sendToKitchen ? 'new' : 'completed',
        'notes': notes,
        'sale_date': now,
        'branch_id': resolvedBranchId,
        'delivery_address': cleanText(deliveryAddress),
        'delivery_phone': cleanText(deliveryPhone),
        'delivery_driver': cleanText(deliveryDriver),
        'delivery_fee': deliveryFee,
        'created_at': now,
        'updated_at': now,
      });

      Map<String, Object?> kitchenCols(SaleItemDraft item) {
        // الخدمة اللي ليها محطة (شاي، وجبة بتتعمل عند الطلب) بتروح المطبخ برضو.
        final station = productsById[item.productId]?.kitchenStation;
        final noStation = (station ?? '').trim().isEmpty;
        if (!sendToKitchen || item.isService || (serviceProducts.contains(item.productId) && noStation)) {
          return <String, Object?>{if (cleanText(item.note) != null) 'item_note': cleanText(item.note)};
        }
        return <String, Object?>{
          'kitchen_status': 'new',
          'kitchen_station': productsById[item.productId]?.kitchenStation,
          if (cleanText(item.note) != null) 'item_note': cleanText(item.note),
        };
      }

      for (final item in items) {
        if (item.isService || serviceProducts.contains(item.productId) || recipeProducts.contains(item.productId)) {
          await txn.insert('sale_items', <String, Object?>{
            'sale_id': saleId,
            'product_id': item.isService ? null : item.productId,
            'product_name': item.productName,
            'quantity': item.quantity,
            'unit_price': item.unitPrice,
            'total': item.total,
            'discount': item.discount,
            'discount_percent': item.percentDiscount,
            ...kitchenCols(item),
            'created_at': now,
          });
          if (recipeProducts.contains(item.productId)) {
            await RecipeStock.consume(
              txn,
              productId: item.productId,
              quantity: item.quantity,
              branchId: branchByProduct[item.productId]!,
              note: tr('note_sale_invoice', <String, Object>{'n': invoiceNumber}),
              now: now,
            );
          }
          continue;
        }
        final itemBranch = branchByProduct[item.productId]!;
        final oldStock = availableByProduct[item.productId]!;
        final newStock = math.max(0.0, oldStock - item.quantity);
        availableByProduct[item.productId] = newStock;
        await txn.insert('sale_items', <String, Object?>{
          'sale_id': saleId,
          'product_id': item.productId,
          'product_name': item.productName,
          'quantity': item.quantity,
          'unit_price': item.unitPrice,
          'total': item.total,
          'discount': item.discount,
          'discount_percent': item.percentDiscount,
          ...kitchenCols(item),
          'created_at': now,
        });
        await txn.update(
          'product_stock',
          <String, Object?>{'quantity': newStock, 'updated_at': now},
          where: 'product_id = ? AND branch_id = ?',
          whereArgs: <Object?>[item.productId, itemBranch],
        );
        await _recomputeTotalStock(txn, item.productId, now);
        await _consumeBatches(txn, item.productId, itemBranch, item.quantity);
        await txn.insert('inventory_movements', <String, Object?>{
          ...CurrentActor.columns,
          'product_id': item.productId,
          'type': 'sale',
          'quantity': -item.quantity,
          'old_stock': oldStock,
          'new_stock': newStock,
          'cost': 0,
          'notes': tr('note_sale_invoice', <String, Object>{'n': invoiceNumber}),
          'branch_id': itemBranch,
          'created_at': now,
        });
      }

      final currentSubscriber = subscriber;
      if (currentSubscriber != null) {
        var currentDebt = currentSubscriber.debts;
        if (remaining > 0) {
          final newDebt = currentDebt + remaining;
          await txn.update(
            'subscribers',
            <String, Object?>{'debts': newDebt, 'updated_at': now},
            where: 'id = ?',
            whereArgs: <Object?>[subscriberId],
          );
          await txn.insert('debts', <String, Object?>{
            ...CurrentActor.columns,
            'subscriber_id': subscriberId,
            'sale_id': saleId,
            'type': 'charge',
            'amount': remaining,
            'balance_after': newDebt,
            'notes': tr('note_credit_sale', <String, Object>{'n': invoiceNumber}),
            'created_at': now,
            'updated_at': now,
          });
          await txn.insert('payments', <String, Object?>{
            ...CurrentActor.columns,
            'subscriber_id': subscriberId,
            'sale_id': saleId,
            'type': 'debt_charge',
            'amount': remaining,
            'previous_debt': currentDebt,
            'new_debt': newDebt,
            'notes': tr('note_credit_sale', <String, Object>{'n': invoiceNumber}),
            'paid_at': now,
            'created_at': now,
          });
          currentDebt = newDebt;
        }
        if (safePaid > 0) {
          await txn.insert('payments', <String, Object?>{
            ...CurrentActor.columns,
            'subscriber_id': subscriberId,
            'sale_id': saleId,
            'type': 'sale',
            'amount': safePaid,
            'payment_method': paymentMethod,
            'previous_debt': currentDebt,
            'new_debt': currentDebt,
            'notes': tr('note_invoice', <String, Object>{'n': invoiceNumber}),
            'paid_at': now,
            'created_at': now,
          });
        }
      } else if (safePaid > 0) {
        await txn.insert('payments', <String, Object?>{
          ...CurrentActor.columns,
          'sale_id': saleId,
          'type': 'sale',
          'amount': safePaid,
          'payment_method': paymentMethod,
          'notes': tr('note_invoice', <String, Object>{'n': invoiceNumber}),
          'paid_at': now,
          'created_at': now,
        });
      }

      return Sale(
        id: saleId,
        invoiceNumber: invoiceNumber,
        subscriberId: subscriberId,
        customerName: resolvedCustomer,
        subtotal: subtotal,
        discount: safeDiscount,
        taxAmount: taxAmount,
        totalAmount: total,
        paidAmount: safePaid,
        remainingAmount: remaining,
        tenderedAmount: tendered,
        changeAmount: changeAmount,
        idempotencyKey: cleanKey,
        paymentMethod: paymentMethod,
        status: 'completed',
        tableId: tableId,
        orderType: orderType,
        orderStatus: sendToKitchen ? 'new' : 'completed',
        notes: notes,
        saleDate: nowDate,
        branchId: resolvedBranchId,
        deliveryAddress: cleanText(deliveryAddress),
        deliveryPhone: cleanText(deliveryPhone),
        deliveryDriver: cleanText(deliveryDriver),
        deliveryFee: deliveryFee,
        userId: CurrentActor.userId,
        userName: CurrentActor.userName,
        createdAt: nowDate,
        updatedAt: nowDate,
      );
    });
    AppEvents.instance.notifyDataChanged('sales');
    return sale;
  }

  Future<void> updateOrderStatus(int saleId, String status) async {
    await _db.update(
      'sales',
      <String, Object?>{'order_status': status, 'updated_at': isoNow()},
      where: 'id = ?',
      whereArgs: <Object?>[saleId],
    );
    AppEvents.instance.notifyDataChanged('orders');
  }

  static Future<double> _stockInTxn(
    Transaction txn,
    int productId,
    int branchId, {
    double fallback = 0,
  }) async {
    final rows = await txn.query(
      'product_stock',
      columns: <String>['quantity'],
      where: 'product_id = ? AND branch_id = ?',
      whereArgs: <Object?>[productId, branchId],
      limit: 1,
    );
    if (rows.isNotEmpty) return parseDouble(rows.first['quantity']);
    final any = await txn.query(
      'product_stock',
      columns: <String>['id'],
      where: 'product_id = ?',
      whereArgs: <Object?>[productId],
      limit: 1,
    );
    final initial = any.isEmpty ? fallback : 0.0;
    await txn.insert(
      'product_stock',
      <String, Object?>{
        'product_id': productId,
        'branch_id': branchId,
        'quantity': initial,
        'updated_at': isoNow(),
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    return initial;
  }

  static Future<void> _recomputeTotalStock(
    Transaction txn,
    int productId,
    String now,
  ) async {
    final rows = await txn.rawQuery(
      'SELECT COALESCE(SUM(quantity), 0) AS total FROM product_stock WHERE product_id = ?',
      <Object?>[productId],
    );
    final total = parseDouble(rows.first['total']);
    await txn.update(
      'products',
      <String, Object?>{'stock': total, 'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[productId],
    );
  }

  static Future<void> _consumeBatches(
    Transaction txn,
    int productId,
    int branchId,
    double quantity,
  ) async {
    final rows = await txn.query(
      'product_batches',
      where: 'product_id = ? AND (branch_id = ? OR branch_id IS NULL) AND quantity > 0',
      whereArgs: <Object?>[productId, branchId],
      orderBy: 'expiry_date IS NULL, expiry_date ASC, id ASC',
    );
    var remaining = quantity;
    for (final row in rows) {
      if (remaining <= 0) break;
      final available = parseDouble(row['quantity']);
      final take = math.min(available, remaining);
      final left = available - take;
      await txn.update(
        'product_batches',
        <String, Object?>{'quantity': left < 0.0001 ? 0.0 : left, 'updated_at': isoNow()},
        where: 'id = ?',
        whereArgs: <Object?>[row['id']],
      );
      remaining -= take;
    }
  }

  Future<List<Sale>> listSales({
    DateTime? from,
    DateTime? to,
    int? subscriberId,
    int? branchId,
    int? limit,
    bool completedOnly = false,
  }) async {
    final where = <String>['deleted_at IS NULL'];
    final args = <Object?>[];
    if (completedOnly) where.add("status = 'completed'");
    if (from != null) {
      where.add('sale_date >= ?');
      args.add(from.toIso8601String());
    }
    if (to != null) {
      where.add('sale_date <= ?');
      args.add(to.toIso8601String());
    }
    if (subscriberId != null) {
      where.add('subscriber_id = ?');
      args.add(subscriberId);
    }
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

  Future<List<SaleItem>> itemsForSale(int saleId) async {
    final rows = await _db.query(
      'sale_items',
      where: 'sale_id = ?',
      whereArgs: <Object?>[saleId],
      orderBy: 'id ASC',
    );
    return rows.map(SaleItem.fromMap).toList();
  }

  Future<List<SaleItem>> listAllItems({
    DateTime? from,
    DateTime? to,
    int? branchId,
    bool completedOnly = true,
  }) async {
    final where = <String>['s.deleted_at IS NULL'];
    final args = <Object?>[];
    if (completedOnly) where.add("s.status = 'completed'");
    if (from != null) {
      where.add('s.sale_date >= ?');
      args.add(from.toIso8601String());
    }
    if (to != null) {
      where.add('s.sale_date <= ?');
      args.add(to.toIso8601String());
    }
    final effectiveBranch = BranchScope.effectiveBranchId(branchId);
    if (effectiveBranch != null) {
      where.add('(s.branch_id = ? OR s.branch_id IS NULL)');
      args.add(effectiveBranch);
    }
    final rows = await _db.rawQuery(
      'SELECT si.* FROM sale_items si INNER JOIN sales s ON s.id = si.sale_id '
      'WHERE ${where.join(' AND ')} ORDER BY si.id DESC',
      args,
    );
    return rows.map(SaleItem.fromMap).toList();
  }

  Future<Map<String, dynamic>> salesStats({
    DateTime? startDate,
    DateTime? endDate,
    int? branchId,
  }) async {
    final where = <String>['deleted_at IS NULL', "status = 'completed'"];
    final args = <Object?>[];
    final effectiveBranch = BranchScope.effectiveBranchId(branchId);
    if (effectiveBranch != null) {
      where.add('(branch_id = ? OR branch_id IS NULL)');
      args.add(effectiveBranch);
    }
    if (startDate != null) {
      where.add('sale_date >= ?');
      args.add(startDate.toIso8601String());
    }
    if (endDate != null) {
      where.add('sale_date <= ?');
      args.add(endDate.toIso8601String());
    }
    final rows = await _db.query(
      'sales',
      columns: <String>['total_amount', 'sale_date'],
      where: where.join(' AND '),
      whereArgs: args,
      orderBy: 'sale_date DESC',
    );

    var total = 0.0;
    var today = 0.0;
    var month = 0.0;
    final now = DateTime.now();
    for (final row in rows) {
      final amount = parseDouble(row['total_amount']);
      total += amount;
      final date = parseDate(row['sale_date']);
      if (date != null) {
        if (date.year == now.year && date.month == now.month && date.day == now.day) {
          today += amount;
        }
        if (date.year == now.year && date.month == now.month) {
          month += amount;
        }
      }
    }
    final count = rows.length;
    return <String, dynamic>{
      'success': true,
      'totalSales': total,
      'todaySales': today,
      'monthSales': month,
      'totalTransactions': count,
      'averageSale': count > 0 ? total / count : 0.0,
    };
  }

  Future<Map<String, double>> monthlyRevenue({int months = 6, int? branchId}) async {
    final now = DateTime.now();
    final keys = <String>[];
    final totals = <String, double>{};
    for (var i = months - 1; i >= 0; i--) {
      final d = DateTime(now.year, now.month - i, 1);
      final key = '${d.year}-${d.month.toString().padLeft(2, '0')}';
      keys.add(key);
      totals[key] = 0;
    }
    final start = DateTime(now.year, now.month - (months - 1), 1);
    final end = DateTime(now.year, now.month + 1, 1);
    final where = <String>[
      'deleted_at IS NULL',
      "status = 'completed'",
      'sale_date >= ?',
      'sale_date < ?',
    ];
    final args = <Object?>[start.toIso8601String(), end.toIso8601String()];
    final effectiveBranch = BranchScope.effectiveBranchId(branchId);
    if (effectiveBranch != null) {
      where.add('(branch_id = ? OR branch_id IS NULL)');
      args.add(effectiveBranch);
    }
    final rows = await _db.query(
      'sales',
      columns: <String>['total_amount', 'sale_date'],
      where: where.join(' AND '),
      whereArgs: args,
    );
    for (final row in rows) {
      final date = parseDate(row['sale_date']);
      if (date == null) continue;
      final key = '${date.year}-${date.month.toString().padLeft(2, '0')}';
      if (totals.containsKey(key)) {
        totals[key] = (totals[key] ?? 0) + parseDouble(row['total_amount']);
      }
    }

    final result = <String, double>{};
    for (final key in keys) {
      final month = int.parse(key.split('-')[1]);
      result[Formatters.monthLabel(month)] = totals[key] ?? 0;
    }
    return result;
  }

  Future<double> totalPurchasesCost() async {
    final rows = await _db.rawQuery(
      "SELECT COALESCE(SUM(cost), 0) AS total FROM inventory_movements WHERE type = 'purchase' AND quantity > 0",
    );
    return parseDouble(rows.first['total']);
  }

  /// تكلفة البضاعة المباعة (COGS) للفواتير المكتملة بسعر شراء المنتج.
  Future<double> totalCogs() async {
    final rows = await _db.rawQuery(
      'SELECT COALESCE(SUM(si.quantity * COALESCE(p.buy_price, 0)), 0) AS total '
      'FROM sale_items si '
      'INNER JOIN sales s ON s.id = si.sale_id '
      'LEFT JOIN products p ON p.id = si.product_id '
      "WHERE s.deleted_at IS NULL AND s.status = 'completed'",
    );
    return parseDouble(rows.first['total']);
  }
}
