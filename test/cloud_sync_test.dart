import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/auth_repository.dart';
import 'package:library_management/data/repositories/settings_repository.dart';
import 'package:library_management/models/user.dart';
import 'package:library_management/services/cloud/cloud_remote_data_source.dart';
import 'package:library_management/services/sync/outbox_sync_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// سحابة وهمية في الذاكرة بنفس سلوك جدول sync_rows.
class FakeCloud implements CloudRowStore {
  final Map<String, Map<String, Object?>> rows = <String, Map<String, Object?>>{};
  int _clock = 0;

  String _now() {
    _clock++;
    return DateTime.utc(2027, 1, 1).add(Duration(milliseconds: _clock)).toIso8601String();
  }

  @override
  Future<void> upsert({
    required String cloudId,
    required String tenant,
    required String table,
    required String rowId,
    required String dataJson,
    required bool deleted,
    required String changedAt,
  }) async {
    rows[cloudId] = <String, Object?>{
      'tenant': tenant,
      'tbl': table,
      'row_id': rowId,
      'data': dataJson,
      'deleted': deleted,
      'changed_at': changedAt,
      'updated': _now(),
    };
  }

  @override
  Future<CloudRowPage> listChanged({
    required String tenant,
    required String since,
    String? cursor,
    int limit = 100,
  }) async {
    final list = rows.entries
        .where((e) => e.value['tenant'] == tenant && '${e.value['updated']}'.compareTo(since) >= 0)
        .toList()
      ..sort((a, b) => '${a.value['updated']}'.compareTo('${b.value['updated']}'));
    var start = 0;
    if (cursor != null) start = list.indexWhere((e) => e.key == cursor) + 1;
    final page = list.skip(start).take(limit).toList();
    return CloudRowPage(
      <CloudRow>[
        for (final e in page)
          CloudRow(
            id: e.key,
            table: '${e.value['tbl']}',
            rowId: '${e.value['row_id']}',
            data: e.value['deleted'] == true
                ? <String, dynamic>{}
                : Map<String, dynamic>.from(_decode('${e.value['data']}')),
            deleted: e.value['deleted'] == true,
            changedAt: '${e.value['changed_at']}',
            serverUpdatedAt: '${e.value['updated']}',
          ),
      ],
      hasMore: start + page.length < list.length,
    );
  }
}

Map<String, Object?> _decode(String json) => Map<String, Object?>.from(jsonDecode(json) as Map);

void main() {
  sqfliteFfiInit();

  test('cloud ids are stable, short and allowed by Appwrite', () {
    final a = CloudRemoteDataSource.cloudIdFor('team1', 'sales', '10000000001');
    expect(a, CloudRemoteDataSource.cloudIdFor('team1', 'sales', '10000000001'));
    expect(a == CloudRemoteDataSource.cloudIdFor('team2', 'sales', '10000000001'), isFalse);
    expect(a.length, 36);
    expect(RegExp(r'^[a-z0-9]+$').hasMatch(a), isTrue);
  });

  test('two devices of one shop sync through the cloud, passwords stay home', () async {
    final cloud = FakeCloud();
    final dbA = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
    final settingsA = SettingsRepository(dbA);
    final syncA = OutboxSyncService(dbA, settingsA);
    syncA.cloudRemote = () => CloudRemoteDataSource(
          store: cloud,
          tenant: 'shop1',
          settingsRepository: settingsA,
        );
    await syncA.init();
    expect(syncA.isEnabled, isTrue);
    final user = await AuthRepository(dbA).createUser(
      username: 'cashier1',
      password: 'secret123',
      role: UserRole.cashier,
    );
    final now = DateTime.now().toIso8601String();
    await dbA.db.insert('branches', <String, Object?>{'name': 'فرع التجربة', 'created_at': now, 'updated_at': now});
    await syncA.syncNow();
    expect(syncA.lastError, isNull);
    expect(cloud.rows, isNotEmpty);
    final usersInCloud = cloud.rows.values.where((r) => r['tbl'] == 'users').toList();
    expect(usersInCloud, isNotEmpty);
    for (final row in usersInCloud) {
      expect('${row['data']}'.contains('password'), isFalse);
    }

    // جهاز تاني لنفس المحل (إعدادات تانية) بيسحب نفس البيانات.
    final branches = cloud.rows.values.where((r) => r['tbl'] == 'branches').toList();
    expect(branches.where((r) => '${r['data']}'.contains('فرع التجربة')), hasLength(1));
    final dir = await Directory.systemTemp.createTemp('cloud_b');
    final dbB = await AppDatabase.open(path: '${dir.path}/b.db', factory: databaseFactoryFfi);
    final settingsB = SettingsRepository(dbB);
    final syncB = OutboxSyncService(dbB, settingsB);
    syncB.cloudRemote = () => CloudRemoteDataSource(store: cloud, tenant: 'shop1', settingsRepository: settingsB);
    await syncB.init();
    await dbB.db.delete('sync_outbox');
    await syncB.syncNow();
    expect(syncB.lastError, isNull);
    final pulledBranches = await dbB.db.query('branches', where: 'name = ?', whereArgs: <Object?>['فرع التجربة']);
    expect(pulledBranches, hasLength(1));
    final pulledUser = await AuthRepository(dbB).findByUsername('cashier1');
    expect(pulledUser, isNotNull);
    await dbB.close();
    await dir.delete(recursive: true);

    // محل تاني ما بيشوفش حاجة.
    final other = CloudRemoteDataSource(store: cloud, tenant: 'shop2', settingsRepository: settingsA);
    expect(await other.pullChanges(since: DateTime.utc(2000)), isEmpty);
    expect(user.id, isNotNull);
    await dbA.close();
  });

  test('pulled users keep the local password', () async {
    final cloud = FakeCloud();
    final db = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
    final settings = SettingsRepository(db);
    final auth = AuthRepository(db);
    final user = await auth.createUser(username: 'owner2', password: 'secret123', role: UserRole.admin);
    final row = (await db.db.query('users', where: 'id = ?', whereArgs: <Object?>[user.id])).first;
    final remoteData = Map<String, Object?>.from(row)
      ..remove('password_hash')
      ..remove('password_salt')
      ..['full_name'] = 'اسم جديد'
      ..['updated_at'] = DateTime.now().add(const Duration(minutes: 1)).toIso8601String();
    await cloud.upsert(
      cloudId: CloudRemoteDataSource.cloudIdFor('shop1', 'users', '${user.id}'),
      tenant: 'shop1',
      table: 'users',
      rowId: '${user.id}',
      dataJson: jsonEncode(remoteData),
      deleted: false,
      changedAt: '${remoteData['updated_at']}',
    );
    await db.db.delete('sync_outbox');
    final sync = OutboxSyncService(db, settings);
    sync.cloudRemote = () => CloudRemoteDataSource(store: cloud, tenant: 'shop1', settingsRepository: settings);
    await sync.init();
    await sync.syncNow();
    expect(sync.lastError, isNull);
    final after = await auth.getById(user.id!);
    expect(after!.fullName, 'اسم جديد');
    expect(await auth.authenticate('owner2', 'secret123'), isNotNull);
    await db.close();
  });
}
