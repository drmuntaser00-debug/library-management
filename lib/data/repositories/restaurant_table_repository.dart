import 'package:sqflite/sqflite.dart';

import '../../models/restaurant_table.dart';
import '../../utils/type_parsers.dart';
import '../data_exception.dart';
import '../database/app_database.dart';
import 'product_repository.dart';
import '../../services/security/current_actor.dart';

/// إدارة طاولات المطعم/الكافيه.
class RestaurantTableRepository {
  RestaurantTableRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  Future<List<RestaurantTable>> list({int? branchId, bool includeDeleted = false}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (!includeDeleted) where.add('deleted_at IS NULL');
    if (branchId != null) {
      where.add('(branch_id = ? OR branch_id IS NULL)');
      args.add(branchId);
    }
    final rows = await _db.query(
      'restaurant_tables',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args,
      orderBy: 'id ASC',
    );
    return rows.map(RestaurantTable.fromMap).toList();
  }

  Future<RestaurantTable> create({
    required String number,
    String? name,
    int capacity = 4,
    String status = 'free',
    int? branchId,
  }) async {
    final trimmed = number.trim();
    if (trimmed.isEmpty) throw const DataException('err_table_number_required');
    final nowDate = DateTime.now();
    final now = nowDate.toIso8601String();
    final targetBranch = branchId ?? await ProductRepository.defaultBranchId(_db);
    final id = await _db.insert('restaurant_tables', <String, Object?>{
      ...CurrentActor.columns,
      'branch_id': targetBranch,
      'number': trimmed,
      'name': (name == null || name.trim().isEmpty) ? null : name.trim(),
      'capacity': capacity,
      'status': status,
      'created_at': now,
      'updated_at': now,
    });
    return RestaurantTable(
      id: id,
      branchId: targetBranch,
      number: trimmed,
      name: (name == null || name.trim().isEmpty) ? null : name.trim(),
      capacity: capacity,
      status: status,
      createdAt: nowDate,
      updatedAt: nowDate,
    );
  }

  Future<RestaurantTable> update(RestaurantTable table) async {
    final id = table.id;
    if (id == null) throw const DataException('err_table_id_missing');
    final updated = table.copyWith(updatedAt: DateTime.now());
    final data = updated.toMap()
      ..remove('id')
      ..remove('created_at')
      ..remove('deleted_at');
    await _db.update('restaurant_tables', data, where: 'id = ?', whereArgs: <Object?>[id]);
    return updated;
  }

  Future<void> setStatus(int id, String status) async {
    await _db.update(
      'restaurant_tables',
      <String, Object?>{'status': status, 'updated_at': isoNow()},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> softDelete(int id) async {
    final now = isoNow();
    await _db.update(
      'restaurant_tables',
      <String, Object?>{'deleted_at': now, 'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }
}
