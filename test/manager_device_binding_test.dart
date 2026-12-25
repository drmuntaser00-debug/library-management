import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/auth_repository.dart';
import 'package:library_management/data/repositories/settings_repository.dart';
import 'package:library_management/models/user.dart';
import 'package:library_management/services/sync/hub_session.dart';
import 'package:library_management/services/sync/lan_sync_hub.dart';
import 'package:library_management/services/sync/manager_device_binding.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase db;
  late SettingsRepository settings;
  late ManagerDeviceBindingStore store;

  setUp(() async {
    db = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
    settings = SettingsRepository(db);
    store = ManagerDeviceBindingStore(settings);
  });

  tearDown(() async {
    await db.close();
  });

  group('ManagerDeviceBindingStore', () {
    test('first login binds the device, same device passes, other device is rejected', () async {
      final first = await store.checkAndBind(
        username: 'Boss',
        deviceId: 'phone-1',
        deviceName: 'iPhone 11',
      );
      expect(first.allowed, isTrue);
      expect(first.verdict, ManagerBindingVerdict.bound);
      expect(first.binding!.deviceId, 'phone-1');

      final second = await store.checkAndBind(
        username: 'boss',
        deviceId: 'phone-1',
        deviceName: 'iPhone 11',
      );
      expect(second.allowed, isTrue);
      expect(second.verdict, ManagerBindingVerdict.allowed);

      final other = await store.checkAndBind(
        username: 'boss',
        deviceId: 'phone-2',
        deviceName: 'Huawei',
      );
      expect(other.allowed, isFalse);
      expect(other.verdict, ManagerBindingVerdict.mismatch);
      expect(other.code, ManagerDeviceBindingStore.codeMismatch);

      final binding = await store.bindingFor('boss');
      expect(binding, isNotNull);
      expect(binding!.deviceName, 'iPhone 11');
      expect(binding.boundAt, isNotNull);
    });

    test('requires a device id for manager binding', () async {
      final decision = await store.checkAndBind(username: 'boss', deviceId: '  ');
      expect(decision.allowed, isFalse);
      expect(decision.code, ManagerDeviceBindingStore.codeDeviceRequired);
      expect(await store.bindingFor('boss'), isNull);
    });

    test('clear frees the account for a new device and loadAll lists bindings', () async {
      await store.checkAndBind(username: 'boss', deviceId: 'phone-1');
      await store.checkAndBind(username: 'admin2', deviceId: 'phone-9');
      var all = await store.loadAll();
      expect(all.keys.toSet(), <String>{'boss', 'admin2'});
      await store.clear('boss');
      all = await store.loadAll();
      expect(all.containsKey('boss'), isFalse);
      final again = await store.checkAndBind(username: 'boss', deviceId: 'phone-2');
      expect(again.allowed, isTrue);
      expect(again.verdict, ManagerBindingVerdict.bound);
    });
  });

  group('HubSessionStore.revokeForUsername', () {
    test('revokes only that user sessions', () {
      final sessions = HubSessionStore();
      sessions.issue(userId: 1, username: 'boss', role: UserRole.admin);
      sessions.issue(userId: 1, username: 'boss', role: UserRole.admin);
      sessions.issue(userId: 2, username: 'cashier1', role: UserRole.cashier);
      expect(sessions.revokeForUsername('BOSS'), 2);
      expect(sessions.length, 1);
    });
  });

  group('LanSyncHub manager binding', () {
    test('manager login binds a device and rejects another, unless cleared', () async {
      final hub = LanSyncHub(appDatabase: db, settingsRepository: settings);
      await hub.ensureDeviceId();
      final auth = AuthRepository(db);
      await auth.createUser(username: 'boss', password: 'secret123', role: UserRole.admin);

      final wrong = await hub.verifyLogin(
        username: 'boss',
        password: 'wrong-password',
        deviceId: 'phone-1',
        fromServerDevice: false,
      );
      expect(wrong, isNull);
      expect(await store.bindingFor('boss'), isNull);

      final bound = await hub.verifyLogin(
        username: 'boss',
        password: 'secret123',
        deviceId: 'phone-1',
        deviceName: 'iPhone',
        fromServerDevice: false,
      );
      expect(bound, isNotNull);
      expect(bound!.deviceId, 'phone-1');

      await expectLater(
        hub.verifyLogin(
          username: 'boss',
          password: 'secret123',
          deviceId: 'phone-2',
          fromServerDevice: false,
        ),
        throwsA(
          isA<HubLoginRejected>().having(
            (e) => e.code,
            'code',
            ManagerDeviceBindingStore.codeMismatch,
          ),
        ),
      );

      await store.clear('boss');
      final rebound = await hub.verifyLogin(
        username: 'boss',
        password: 'secret123',
        deviceId: 'phone-2',
        fromServerDevice: false,
      );
      expect(rebound, isNotNull);
      expect(rebound!.deviceId, 'phone-2');
      await hub.dispose();
    });
  });
}
