import 'package:sqflite/sqflite.dart';

import '../../models/supplier.dart';
import '../../utils/type_parsers.dart';
import '../data_exception.dart';
import '../database/app_database.dart';
import '../../services/security/current_actor.dart';

class SupplierRepository {
  SupplierRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  Future<List<Supplier>> list({bool includeInactive = false}) async {
    final where = <String>['deleted_at IS NULL'];
    if (!includeInactive) where.add('is_active = 1');
    final rows = await _db.query(
      'suppliers',
      where: where.join(' AND '),
      orderBy: 'name COLLATE NOCASE ASC',
    );
    return rows.map(Supplier.fromMap).toList();
  }

  Future<int> count() async {
    final rows = await _db.rawQuery(
      'SELECT COUNT(*) AS c FROM suppliers WHERE deleted_at IS NULL',
    );
    return parseInteger(rows.first['c']);
  }

  Future<Supplier> create({
    required String name,
    String? phone,
    String? email,
    String? address,
    String? notes,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw const DataException('err_supplier_name_required');
    final now = DateTime.now();
    final iso = now.toIso8601String();
    final id = await _db.insert('suppliers', <String, Object?>{
      ...CurrentActor.columns,
      'name': trimmed,
      'phone': phone?.trim(),
      'email': email?.trim(),
      'address': address?.trim(),
      'notes': notes?.trim(),
      'is_active': 1,
      'created_at': iso,
      'updated_at': iso,
    });
    return Supplier(
      id: id,
      name: trimmed,
      phone: phone?.trim(),
      email: email?.trim(),
      address: address?.trim(),
      notes: notes?.trim(),
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<Supplier> update(Supplier supplier) async {
    final id = supplier.id;
    if (id == null) throw const DataException('err_supplier_id_missing');
    if (supplier.name.trim().isEmpty) throw const DataException('err_supplier_name_required');
    final updated = supplier.copyWith(updatedAt: DateTime.now());
    final data = updated.toMap()
      ..remove('id')
      ..remove('created_at');
    await _db.update('suppliers', data, where: 'id = ?', whereArgs: <Object?>[id]);
    return updated;
  }

  Future<void> softDelete(int id) async {
    final now = isoNow();
    await _db.update(
      'suppliers',
      <String, Object?>{'deleted_at': now, 'is_active': 0, 'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }
}
