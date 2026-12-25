import 'package:sqflite/sqflite.dart';

import 'sync_triggers.dart';

/// نطاقات أرقام الصفوف لكل جهاز، عشان جهازين شغالين أوفلاين ما يعملوش
/// صف بنفس الرقم ويمسح واحد التاني وقت المزامنة.
///
/// السيرفر بياخد النطاق 0 (الأرقام العادية 1، 2، 3…). كل جهاز موظف بياخد
/// رقم خانة من السيرفر أول ما يتصل، وأرقام صفوفه الجديدة بتبدأ من
/// خانة × [slotSize]. عشرة مليار رقم لكل جهاز، وتكفي لأكتر من 900 ألف جهاز
/// في حدود أرقام SQLite (64 بت).
class IdRanges {
  IdRanges._();

  static const int slotSize = 10000000000;
  static const int maxSlot = 900000;
  static const String settingKey = 'sync_id_slot';

  /// الجداول اللي بتتزامن بين الأجهزة.
  static List<String> get tables => SyncTriggers.tables;

  static int lowerBound(int slot) => slot * slotSize;
  static int upperBound(int slot) => (slot + 1) * slotSize;

  /// خانة الجهاز ده (0 للسيرفر أو للجهاز اللي شغال لوحده).
  static Future<int> currentSlot(DatabaseExecutor db) async {
    try {
      final rows = await db.query(
        'settings',
        columns: <String>['value'],
        where: 'key = ?',
        whereArgs: <Object?>[settingKey],
        limit: 1,
      );
      if (rows.isEmpty) return 0;
      final slot = int.tryParse('${rows.first['value'] ?? ''}') ?? 0;
      return slot < 0 || slot > maxSlot ? 0 : slot;
    } catch (_) {
      return 0;
    }
  }

  /// تطبيق خانة الجهاز: الصفوف الجديدة في كل جدول بتتزامن بتاخد أرقام من نطاقه.
  static Future<void> apply(Database db, int slot) async {
    if (slot < 0 || slot > maxSlot) return;
    await db.transaction((txn) async {
      await txn.insert(
        'settings',
        <String, Object?>{
          'key': settingKey,
          'value': '$slot',
          'updated_at': DateTime.now().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      if (slot == 0) return;
      final floor = lowerBound(slot);
      for (final table in tables) {
        final rows = await txn.query(
          'sqlite_sequence',
          columns: <String>['seq'],
          where: 'name = ?',
          whereArgs: <Object?>[table],
        );
        if (rows.isEmpty) {
          await txn.insert('sqlite_sequence', <String, Object?>{'name': table, 'seq': floor});
          continue;
        }
        final seq = (rows.first['seq'] as int?) ?? 0;
        // لو الجهاز كان مستخدم نطاق تاني قبل كده، ننقله لنطاقه الجديد.
        if (seq < floor || seq >= upperBound(slot)) {
          await txn.update(
            'sqlite_sequence',
            <String, Object?>{'seq': floor},
            where: 'name = ?',
            whereArgs: <Object?>[table],
          );
        }
      }
    });
  }

  /// أكبر رقم في نطاق الجهاز ده لجدول معيّن (مفيد لترقيم الفواتير).
  static Future<int> localMax(DatabaseExecutor db, String table, int slot) async {
    final rows = await db.rawQuery(
      'SELECT COALESCE(MAX(id), 0) AS m FROM $table WHERE id >= ? AND id < ?',
      <Object?>[lowerBound(slot), upperBound(slot)],
    );
    final value = (rows.first['m'] as int?) ?? 0;
    return value == 0 ? 0 : value - lowerBound(slot);
  }
}
