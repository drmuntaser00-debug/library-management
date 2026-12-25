import 'package:sqflite/sqflite.dart';

import '../../models/license_alert.dart';
import '../data_exception.dart';
import '../database/app_database.dart';

/// تنبيهات انتهاء التراخيص والعقود مع مرفق اختياري.
class LicenseRepository {
  LicenseRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  Future<List<LicenseAlert>> listAlerts() async {
    final rows = await _db.query(
      'license_alerts',
      where: 'deleted_at IS NULL',
      orderBy: 'expires_at ASC',
    );
    return rows.map(LicenseAlert.fromMap).toList();
  }

  Future<LicenseAlert> saveAlert(LicenseAlert alert) async {
    if (alert.title.trim().isEmpty) throw const DataException('err_license_title_required');
    if (alert.remindDays < 0) throw const DataException('err_remind_days_invalid');
    final now = DateTime.now();
    final updated = alert.copyWith(updatedAt: now);
    if (updated.id == null) {
      final data = updated.toMap()..remove('id');
      final id = await _db.insert('license_alerts', data);
      return LicenseAlert.fromMap(<String, dynamic>{...updated.toMap(), 'id': id});
    }
    final data = updated.toMap()
      ..remove('id')
      ..remove('created_at');
    await _db.update('license_alerts', data, where: 'id = ?', whereArgs: <Object?>[updated.id]);
    return updated;
  }

  Future<void> setStatus(int id, String status) async {
    await _db.update(
      'license_alerts',
      <String, Object?>{'status': status, 'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> deleteAlert(int id) async {
    final now = DateTime.now().toIso8601String();
    await _db.update(
      'license_alerts',
      <String, Object?>{'deleted_at': now, 'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  /// التراخيص النشطة التي انتهت أو ستقترب خلال فترة التذكير الخاصة بكل منها.
  Future<List<LicenseAlert>> expiringSoon() async {
    final all = await listAlerts();
    return all.where((alert) => alert.needsAttention).toList();
  }
}
