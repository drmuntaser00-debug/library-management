import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/database/id_ranges.dart';
import 'package:library_management/data/repositories/settings_repository.dart';
import 'package:library_management/services/sync/lan_sync_hub.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('each staff device creates rows in its own id range', () async {
    final db = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
    final now = DateTime.now().toIso8601String();
    Future<int> addBranch(String name) => db.db.insert('branches', <String, Object?>{
          'name': name,
          'created_at': now,
          'updated_at': now,
        });
    await IdRanges.apply(db.db, 1);
    final idA = await addBranch('فرع أ');
    expect(idA, greaterThan(IdRanges.lowerBound(1)));
    expect(idA, lessThan(IdRanges.upperBound(1)));
    expect(await IdRanges.currentSlot(db.db), 1);
    expect(await IdRanges.localMax(db.db, 'branches', 1), 1);
    // نفس الجهاز لو اتنقل لخانة تانية، أرقامه الجديدة بتبدأ من نطاقها.
    await IdRanges.apply(db.db, 2);
    final idB = await addBranch('فرع ب');
    expect(idB, greaterThan(IdRanges.lowerBound(2)));
    expect(idB, lessThan(IdRanges.upperBound(2)));
    await db.close();
  });

  test('server hands out stable slots per device', () async {
    final db = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
    final hub = LanSyncHub(appDatabase: db, settingsRepository: SettingsRepository(db));
    await hub.ensureDeviceId();
    final first = await hub.idSlotFor('phone-1');
    final second = await hub.idSlotFor('phone-2');
    expect(first, 1);
    expect(second, 2);
    expect(await hub.idSlotFor('phone-1'), 1);
    expect(await hub.idSlotFor(hub.deviceId), 0);
    await hub.dispose();
    await db.close();
  });

  test('applying a slot keeps a device inside its range', () async {
    final db = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
    await IdRanges.apply(db.db, 3);
    await IdRanges.apply(db.db, 3);
    final rows = await db.db.query('sqlite_sequence', where: 'name = ?', whereArgs: <Object?>['sales']);
    expect(rows.single['seq'], IdRanges.lowerBound(3));
    await db.close();
  });
}
