import 'package:sqflite/sqflite.dart';

import '../../models/product_batch.dart';
import '../../utils/type_parsers.dart';
import '../data_exception.dart';
import '../database/app_database.dart';
import 'product_repository.dart';
import '../../l10n/ui_strings.dart';

/// دفعات المخزون (رقم التشغيلة/الصلاحية) للصيدليات وغيرها.
class ProductBatchRepository {
  ProductBatchRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  Future<List<ProductBatch>> listForProduct(
    int productId, {
    int? branchId,
    bool availableOnly = false,
  }) async {
    final where = <String>['product_id = ?'];
    final args = <Object?>[productId];
    if (branchId != null) {
      where.add('(branch_id = ? OR branch_id IS NULL)');
      args.add(branchId);
    }
    if (availableOnly) where.add('quantity > 0');
    final rows = await _db.query(
      'product_batches',
      where: where.join(' AND '),
      whereArgs: args,
      orderBy: 'expiry_date IS NULL, expiry_date ASC, id ASC',
    );
    return rows.map((row) => ProductBatch.fromMap(row)).toList();
  }

  /// إضافة دفعة جديدة وزيادة مخزون الفرع بنفس الكمية.
  Future<ProductBatch> addBatch({
    required int productId,
    int? branchId,
    String? batchNo,
    DateTime? expiryDate,
    required double quantity,
    double cost = 0,
    String? notes,
  }) async {
    if (quantity <= 0) throw const DataException('err_qty_positive');
    final nowDate = DateTime.now();
    final now = nowDate.toIso8601String();
    final targetBranch = branchId ?? await ProductRepository.defaultBranchId(_db);
    final cleanBatch = batchNo == null || batchNo.trim().isEmpty ? null : batchNo.trim();
    final id = await _db.insert('product_batches', <String, Object?>{
      'product_id': productId,
      'branch_id': targetBranch,
      'batch_no': cleanBatch,
      'expiry_date': isoOrNull(expiryDate),
      'quantity': quantity,
      'created_at': now,
      'updated_at': now,
    });
    try {
      await ProductRepository(_appDatabase).adjustStock(
        productId: productId,
        type: 'purchase',
        quantity: quantity,
        cost: cost,
        notes: notes ?? (cleanBatch == null ? tr('note_stock_batch') : tr('note_batch', <String, Object>{'b': cleanBatch})),
        branchId: targetBranch,
      );
    } catch (_) {
      await _db.delete('product_batches', where: 'id = ?', whereArgs: <Object?>[id]);
      rethrow;
    }
    return ProductBatch(
      id: id,
      productId: productId,
      branchId: targetBranch,
      batchNo: cleanBatch,
      expiryDate: expiryDate,
      quantity: quantity,
      createdAt: nowDate,
      updatedAt: nowDate,
    );
  }

  /// الدفعات التي ستنتهي خلال [withinDays] يوم (أو انتهت بالفعل) وما زال بها رصيد.
  Future<List<ProductBatch>> nearExpiry({int withinDays = 30, int? branchId}) async {
    final limitDate = DateTime.now().add(Duration(days: withinDays));
    final where = <String>[
      'b.quantity > 0',
      'b.expiry_date IS NOT NULL',
      'p.deleted_at IS NULL',
    ];
    final args = <Object?>[];
    if (branchId != null) {
      where.add('(b.branch_id = ? OR b.branch_id IS NULL)');
      args.add(branchId);
    }
    final rows = await _db.rawQuery(
      'SELECT b.*, p.name AS product_name FROM product_batches b '
      'INNER JOIN products p ON p.id = b.product_id '
      'WHERE ${where.join(' AND ')}',
      args,
    );
    final list = <ProductBatch>[];
    for (final row in rows) {
      final batch = ProductBatch.fromMap(row, productName: row['product_name'] as String?);
      final expiry = batch.expiryDate;
      if (expiry == null) continue;
      if (!expiry.isAfter(limitDate)) list.add(batch);
    }
    list.sort((a, b) => a.expiryDate!.compareTo(b.expiryDate!));
    return list;
  }
}
