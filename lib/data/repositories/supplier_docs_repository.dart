import 'package:sqflite/sqflite.dart';

import '../../models/supplier_docs.dart';
import '../data_exception.dart';
import '../database/app_database.dart';

/// عروض أسعار الموردين ومرتجعاتهم.
class SupplierDocsRepository {
  SupplierDocsRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  Future<List<SupplierQuote>> listQuotes({String? status}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (status != null && status.isNotEmpty) {
      where.add('status = ?');
      args.add(status);
    }
    final rows = await _db.query(
      'supplier_quotes',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args,
      orderBy: 'product_name COLLATE NOCASE ASC, unit_price ASC',
    );
    return rows.map(SupplierQuote.fromMap).toList();
  }

  Future<SupplierQuote> saveQuote(SupplierQuote quote) async {
    if (quote.supplierName.trim().isEmpty) throw const DataException('err_supplier_name_required');
    if (quote.productName.trim().isEmpty) throw const DataException('err_item_name_required');
    if (quote.unitPrice <= 0) throw const DataException('err_unit_price_positive');
    final now = DateTime.now();
    final updated = quote.copyWith(updatedAt: now);
    if (updated.id == null) {
      final data = updated.toMap()..remove('id');
      final id = await _db.insert('supplier_quotes', data);
      return SupplierQuote.fromMap(<String, dynamic>{...updated.toMap(), 'id': id});
    }
    final data = updated.toMap()
      ..remove('id')
      ..remove('created_at');
    await _db.update('supplier_quotes', data, where: 'id = ?', whereArgs: <Object?>[updated.id]);
    return updated;
  }

  Future<void> setQuoteStatus(int id, String status) async {
    await _db.update(
      'supplier_quotes',
      <String, Object?>{'status': status, 'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> deleteQuote(int id) async {
    await _db.delete('supplier_quotes', where: 'id = ?', whereArgs: <Object?>[id]);
  }

  /// تجميع العروض المفتوحة حسب الصنف مرتبة بالأرخص أولاً للمقارنة.
  Future<Map<String, List<SupplierQuote>>> quotesByProduct() async {
    final quotes = await listQuotes(status: 'open');
    final grouped = <String, List<SupplierQuote>>{};
    for (final quote in quotes) {
      grouped.putIfAbsent(quote.productName, () => <SupplierQuote>[]).add(quote);
    }
    for (final list in grouped.values) {
      list.sort((a, b) => a.unitPrice.compareTo(b.unitPrice));
    }
    return grouped;
  }

  Future<List<SupplierReturn>> listReturns({String? status}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (status != null && status.isNotEmpty) {
      where.add('status = ?');
      args.add(status);
    }
    final rows = await _db.query(
      'supplier_returns',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args,
      orderBy: 'created_at DESC',
    );
    return rows.map(SupplierReturn.fromMap).toList();
  }

  Future<SupplierReturn> saveReturn(SupplierReturn item) async {
    if (item.supplierName.trim().isEmpty) throw const DataException('err_supplier_name_required');
    if (item.productName.trim().isEmpty) throw const DataException('err_item_name_required');
    if (item.quantity <= 0) throw const DataException('err_qty_positive');
    final now = DateTime.now();
    final updated = item.copyWith(updatedAt: now);
    if (updated.id == null) {
      final data = updated.toMap()..remove('id');
      final id = await _db.insert('supplier_returns', data);
      return SupplierReturn.fromMap(<String, dynamic>{...updated.toMap(), 'id': id});
    }
    final data = updated.toMap()
      ..remove('id')
      ..remove('created_at');
    await _db.update('supplier_returns', data, where: 'id = ?', whereArgs: <Object?>[updated.id]);
    return updated;
  }

  Future<void> setReturnStatus(int id, String status) async {
    await _db.update(
      'supplier_returns',
      <String, Object?>{'status': status, 'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> deleteReturn(int id) async {
    await _db.delete('supplier_returns', where: 'id = ?', whereArgs: <Object?>[id]);
  }
}
