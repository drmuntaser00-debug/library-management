import 'package:sqflite/sqflite.dart';

import '../../models/models.dart';
import '../../utils/type_parsers.dart';
import '../data_exception.dart';
import '../database/app_database.dart';
import '../../services/security/current_actor.dart';

/// إدارة الفروع (إنشاء، تعديل، حذف ناعم).
class BranchRepository {
  BranchRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  Future<List<Branch>> list({bool onlyActive = false}) async {
    final where = <String>['deleted_at IS NULL'];
    if (onlyActive) where.add('is_active = 1');
    final rows = await _db.query(
      'branches',
      where: where.join(' AND '),
      orderBy: 'id ASC',
    );
    return rows.map(Branch.fromMap).toList();
  }

  Future<int> count() async {
    final rows = await _db.rawQuery(
      'SELECT COUNT(*) AS c FROM branches WHERE deleted_at IS NULL',
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  Future<Branch?> getById(int id) async {
    final rows = await _db.query(
      'branches',
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Branch.fromMap(rows.first);
  }

  Future<Branch> create({
    required String name,
    String? code,
    String? address,
    String? phone,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw const DataException('err_branch_name_required');
    final nowDate = DateTime.now();
    final now = nowDate.toIso8601String();
    final cleanCode = (code == null || code.trim().isEmpty) ? null : code.trim();
    if (cleanCode != null) {
      final existing = await _db.query(
        'branches',
        where: 'code = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[cleanCode],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        throw const DataException('err_branch_code_taken');
      }
    }
    final id = await _db.insert('branches', <String, Object?>{
      ...CurrentActor.columns,
      'name': trimmed,
      'code': cleanCode,
      'address': address?.trim(),
      'phone': phone?.trim(),
      'is_active': 1,
      'created_at': now,
      'updated_at': now,
    });
    return Branch(
      id: id,
      name: trimmed,
      code: cleanCode,
      address: address?.trim(),
      phone: phone?.trim(),
      isActive: true,
      createdAt: nowDate,
      updatedAt: nowDate,
    );
  }

  Future<Branch> update(Branch branch) async {
    final id = branch.id;
    if (id == null) throw const DataException('err_branch_id_missing');
    final updated = branch.copyWith(updatedAt: DateTime.now());
    await _db.update(
      'branches',
      updated.toMap()
        ..remove('id')
        ..remove('created_at')
        ..remove('deleted_at'),
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    return updated;
  }

  Future<void> setActive(int id, bool isActive) async {
    await _db.update(
      'branches',
      <String, Object?>{'is_active': boolToInt(isActive), 'updated_at': isoNow()},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> softDelete(int id) async {
    final now = isoNow();
    await _db.update(
      'branches',
      <String, Object?>{'deleted_at': now, 'is_active': 0, 'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }
}
