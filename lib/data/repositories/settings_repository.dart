import 'package:sqflite/sqflite.dart';

import '../../utils/type_parsers.dart';
import '../database/app_database.dart';

/// إعدادات النظام مخزنة كأزواج (مفتاح، قيمة) في جدول settings.
class SettingsRepository {
  SettingsRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  Future<Map<String, String>> getAll() async {
    final rows = await _db.query('settings');
    return <String, String>{
      for (final row in rows) (row['key'] as String): (row['value'] as String?) ?? '',
    };
  }

  Future<String> getString(String key, {String fallback = ''}) async {
    final rows = await _db.query(
      'settings',
      columns: <String>['value'],
      where: 'key = ?',
      whereArgs: <Object?>[key],
      limit: 1,
    );
    if (rows.isEmpty) return fallback;
    final value = rows.first['value'];
    return value is String ? value : fallback;
  }

  Future<double> getDouble(String key, {double fallback = 0}) async {
    final raw = await getString(key, fallback: fallback.toString());
    return double.tryParse(raw) ?? fallback;
  }

  Future<int> getInt(String key, {int fallback = 0}) async {
    final raw = await getString(key, fallback: fallback.toString());
    return int.tryParse(raw) ?? fallback;
  }

  Future<bool> getBool(String key, {bool fallback = false}) async {
    final raw = await getString(key, fallback: fallback ? '1' : '0');
    return parseBool(raw);
  }

  Future<void> setValue(String key, String value) async {
    await _db.insert(
      'settings',
      <String, Object?>{'key': key, 'value': value, 'updated_at': isoNow()},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> setValues(Map<String, String> values) async {
    final now = isoNow();
    await _db.transaction((txn) async {
      for (final entry in values.entries) {
        await txn.insert(
          'settings',
          <String, Object?>{'key': entry.key, 'value': entry.value, 'updated_at': now},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }
}
