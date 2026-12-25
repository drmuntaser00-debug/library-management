import 'package:sqflite/sqflite.dart';

import '../../models/purchase.dart';
import '../../state/app_events.dart';
import '../../utils/type_parsers.dart';
import '../data_exception.dart';
import '../database/app_database.dart';
import 'product_repository.dart';
import '../../services/security/current_actor.dart';

/// فواتير المشتريات من الموردين؛ عند الحفظ تضاف الكميات لمخزون الفرع.
class PurchaseRepository {
  PurchaseRepository(this._appDatabase, this._productRepository);

  final AppDatabase _appDatabase;
  final ProductRepository _productRepository;

  Database get _db => _appDatabase.db;

  Future<PurchaseOrder> createPurchase({
    int? supplierId,
    required List<PurchaseItemDraft> items,
    double paidAmount = 0,
    String? invoiceNo,
    String? notes,
    DateTime? purchaseDate,
    int? branchId,
  }) async {
    if (items.isEmpty) throw const DataException('أضف صنفاً واحداً على الأقل للفاتورة');
    for (final item in items) {
      if (item.quantity <= 0) throw const DataException('الكمية يجب أن تكون أكبر من صفر');
      if (item.unitCost < 0) throw const DataException('التكلفة لا يمكن أن تكون سالبة');
    }
    if (paidAmount < 0) throw const DataException('المبلغ المدفوع لا يمكن أن يكون سالباً');

    final nowDate = purchaseDate ?? DateTime.now();
    final now = nowDate.toIso8601String();
    final total = items.fold<double>(0, (sum, item) => sum + item.total);
    final number = (invoiceNo ?? '').trim().isNotEmpty
        ? invoiceNo!.trim()
        : 'PO-${nowDate.millisecondsSinceEpoch}';

    final purchaseId = await _db.transaction<int>((txn) async {
      final id = await txn.insert('purchase_orders', <String, Object?>{
        ...CurrentActor.columns,
        'supplier_id': supplierId,
        'invoice_no': number,
        'purchase_date': now,
        'total_amount': total,
        'paid_amount': paidAmount,
        'notes': notes?.trim(),
        'branch_id': branchId,
        'status': 'received',
        'created_at': now,
        'updated_at': now,
      });
      for (final item in items) {
        await txn.insert('purchase_items', <String, Object?>{
          ...CurrentActor.columns,
          'purchase_id': id,
          'product_id': item.productId,
          'product_name': item.productName,
          'quantity': item.quantity,
          'unit_cost': item.unitCost,
          'total': item.total,
          'created_at': now,
        });
      }
      return id;
    });

    for (final item in items) {
      await _productRepository.adjustStock(
        productId: item.productId,
        type: 'purchase',
        quantity: item.quantity,
        cost: item.total,
        notes: 'مشتريات $number',
        branchId: branchId,
      );
    }

    String? supplierName;
    if (supplierId != null) {
      final rows = await _db.query(
        'suppliers',
        columns: <String>['name'],
        where: 'id = ?',
        whereArgs: <Object?>[supplierId],
        limit: 1,
      );
      if (rows.isNotEmpty) supplierName = rows.first['name'] as String?;
    }

    AppEvents.instance.notifyDataChanged('purchases');
    return PurchaseOrder(
      id: purchaseId,
      supplierId: supplierId,
      supplierName: supplierName,
      invoiceNo: number,
      purchaseDate: nowDate,
      totalAmount: total,
      paidAmount: paidAmount,
      notes: notes?.trim(),
      branchId: branchId,
      createdAt: nowDate,
      updatedAt: nowDate,
    );
  }

  Future<List<PurchaseOrder>> listPurchases({
    int? supplierId,
    int? branchId,
    int limit = 100,
  }) async {
    final where = <String>['po.deleted_at IS NULL'];
    final args = <Object?>[];
    if (supplierId != null) {
      where.add('po.supplier_id = ?');
      args.add(supplierId);
    }
    if (branchId != null) {
      where.add('(po.branch_id = ? OR po.branch_id IS NULL)');
      args.add(branchId);
    }
    args.add(limit);
    final rows = await _db.rawQuery(
      '''
      SELECT po.*, s.name AS supplier_name
      FROM purchase_orders po
      LEFT JOIN suppliers s ON s.id = po.supplier_id
      WHERE ${where.join(' AND ')}
      ORDER BY po.purchase_date DESC
      LIMIT ?
      ''',
      args,
    );
    return rows.map(PurchaseOrder.fromMap).toList();
  }

  Future<List<PurchaseItem>> itemsForPurchase(int purchaseId) async {
    final rows = await _db.query(
      'purchase_items',
      where: 'purchase_id = ?',
      whereArgs: <Object?>[purchaseId],
      orderBy: 'id ASC',
    );
    return rows.map(PurchaseItem.fromMap).toList();
  }

  Future<double> totalPurchases() async {
    final rows = await _db.rawQuery(
      'SELECT COALESCE(SUM(total_amount), 0) AS t FROM purchase_orders WHERE deleted_at IS NULL',
    );
    return parseDouble(rows.first['t']);
  }
}
