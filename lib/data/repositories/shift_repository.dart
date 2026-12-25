import 'package:sqflite/sqflite.dart';

import '../../models/staff_shift.dart';
import '../../utils/type_parsers.dart';
import '../data_exception.dart';
import '../database/app_database.dart';
import '../../services/security/current_actor.dart';

/// جدولة ورديات الموظفين.
class ShiftRepository {
  ShiftRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  Future<List<StaffShift>> list({
    int? branchId,
    DateTime? from,
    DateTime? to,
  }) async {
    final where = <String>[];
    final args = <Object?>[];
    if (branchId != null) {
      where.add('(branch_id = ? OR branch_id IS NULL)');
      args.add(branchId);
    }
    if (from != null) {
      where.add('shift_date >= ?');
      args.add(from.toIso8601String());
    }
    if (to != null) {
      where.add('shift_date <= ?');
      args.add(to.toIso8601String());
    }
    final rows = await _db.query(
      'staff_shifts',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args,
      orderBy: 'shift_date ASC, start_time ASC',
    );
    return rows.map(StaffShift.fromMap).toList();
  }

  Future<bool> hasConflict(StaffShift shift) async {
    final dayStart = DateTime(shift.shiftDate.year, shift.shiftDate.month, shift.shiftDate.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    final sameDay = await list(from: dayStart, to: dayEnd);
    for (final other in sameDay) {
      if (other.id != null && other.id == shift.id) continue;
      if (other.employeeName.trim() != shift.employeeName.trim()) continue;
      if (StaffShift.overlaps(shift, other)) return true;
    }
    return false;
  }

  Future<StaffShift> save(StaffShift shift, {bool allowOverlap = false}) async {
    if (shift.employeeName.trim().isEmpty) {
      throw const DataException('اسم الموظف مطلوب');
    }
    if (shift.startTime.trim().isEmpty || shift.endTime.trim().isEmpty) {
      throw const DataException('وقت البداية والنهاية مطلوبان');
    }
    if (!allowOverlap && await hasConflict(shift)) {
      throw const DataException('يوجد تداخل مع وردية أخرى لنفس الموظف');
    }
    final now = DateTime.now();
    final updated = shift.copyWith(updatedAt: now);
    if (updated.id == null) {
      final data = updated.toMap()..remove('id');
      data['user_id'] = CurrentActor.userId;
      data['user_name'] = CurrentActor.userName;
      final id = await _db.insert('staff_shifts', data);
      return StaffShift.fromMap(<String, dynamic>{
        ...updated.toMap(),
        'id': id,
      });
    }
    final data = updated.toMap()
      ..remove('id')
      ..remove('created_at');
    await _db.update('staff_shifts', data, where: 'id = ?', whereArgs: <Object?>[updated.id]);
    return updated;
  }

  Future<void> setStatus(int id, String status) async {
    await _db.update(
      'staff_shifts',
      <String, Object?>{'status': status, 'updated_at': isoNow()},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> delete(int id) async {
    await _db.delete('staff_shifts', where: 'id = ?', whereArgs: <Object?>[id]);
  }
}
