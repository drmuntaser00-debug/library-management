import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/auth_repository.dart';
import 'package:library_management/data/repositories/settings_repository.dart';
import 'package:library_management/models/user.dart';
import 'package:library_management/services/sync/hub_server_account.dart';
import 'package:library_management/services/sync/lan_sync_hub.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase db;
  late LanSyncHub hub;
  late AuthRepository auth;

  setUp(() async {
    db = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
    hub = LanSyncHub(appDatabase: db, settingsRepository: SettingsRepository(db));
    await hub.ensureDeviceId();
    auth = AuthRepository(db);
  });

  tearDown(() async {
    await hub.dispose();
    await db.close();
  });

  group('server account', () {
    test('is created once with a reserved username', () async {
      final first = await HubServerAccount.ensure(db);
      final second = await HubServerAccount.ensure(db);
      expect(first['id'], second['id']);
      final rows = await db.db.query(
        'users',
        where: 'username = ?',
        whereArgs: <Object?>['server'],
      );
      expect(rows.length, 1);
      expect(rows.single['job_title'], HubServerAccount.marker);
      expect(rows.single['is_active'], 1);
      expect(HubServerAccount.isReservedUsername('SERVER'), isTrue);
      expect(HubServerAccount.isReservedUsername('cashier1'), isFalse);
    });

    test('is not a person login until a password is set', () async {
      await HubServerAccount.ensure(db);
      expect(await auth.authenticate('server', 'anything'), isNull);
    });

    test('signs in only from the server device', () async {
      await HubServerAccount.setPassword(db, 'hubpass123');
      await expectLater(
        hub.verifyLogin(
          username: 'server',
          password: 'hubpass123',
          deviceId: hub.deviceId,
          fromServerDevice: false,
        ),
        throwsA(
          isA<HubLoginRejected>().having(
            (e) => e.code,
            'code',
            'SERVER_ACCOUNT_SERVER_DEVICE_ONLY',
          ),
        ),
      );
      final session = await hub.verifyLogin(
        username: 'server',
        password: 'hubpass123',
        deviceId: hub.deviceId,
        fromServerDevice: true,
      );
      expect(session, isNotNull);
      expect(session!.username, 'server');
    });

    test('manager accounts bind one device, staff are not restricted', () async {
      await auth.createUser(username: 'boss', password: 'secret123', role: UserRole.admin);
      await auth.createUser(
        username: 'branchboss',
        password: 'secret123',
        role: UserRole.branch_manager,
      );
      await auth.createUser(username: 'cashier1', password: 'secret123', role: UserRole.cashier);
      final bound = await hub.verifyLogin(
        username: 'boss',
        password: 'secret123',
        deviceId: 'dev-phone',
        deviceName: 'iPhone Manager',
        fromServerDevice: false,
      );
      expect(bound, isNotNull);
      expect(bound!.deviceId, 'dev-phone');
      await expectLater(
        hub.verifyLogin(
          username: 'boss',
          password: 'secret123',
          deviceId: 'dev-other',
          fromServerDevice: false,
        ),
        throwsA(
          isA<HubLoginRejected>().having(
            (e) => e.code,
            'code',
            'MANAGER_DEVICE_MISMATCH',
          ),
        ),
      );
      await expectLater(
        hub.verifyLogin(
          username: 'boss',
          password: 'secret123',
          deviceId: '',
          fromServerDevice: false,
        ),
        throwsA(
          isA<HubLoginRejected>().having(
            (e) => e.code,
            'code',
            'MANAGER_DEVICE_ID_REQUIRED',
          ),
        ),
      );
      final staff = await hub.verifyLogin(
        username: 'cashier1',
        password: 'secret123',
        deviceId: 'dev-phone',
        fromServerDevice: false,
      );
      expect(staff, isNotNull);
      final branchManager = await hub.verifyLogin(
        username: 'branchboss',
        password: 'secret123',
        deviceId: 'dev-phone',
        fromServerDevice: false,
      );
      expect(branchManager, isNotNull);
      expect(branchManager!.role, UserRole.branch_manager);
      final boss = await hub.verifyLogin(
        username: 'boss',
        password: 'secret123',
        deviceId: hub.deviceId,
        fromServerDevice: true,
      );
      expect(boss, isNotNull);
    });

    test('a device cannot overwrite or delete the server account through sync', () async {
      final server = await HubServerAccount.ensure(db);
      final stats = await hub.applyPushChanges(
        <dynamic>[
          <String, dynamic>{
            'table': 'users',
            'row': <String, dynamic>{
              'id': server['id'],
              'username': 'server',
              'role': 'cashier',
              'is_active': 0,
              'deleted_at': '2026-12-24T10:00:00.000',
              'created_at': '2026-12-24T10:00:00.000',
              'updated_at': '2026-12-24T12:00:00.000',
            },
          },
        ],
        deviceId: 'dev-a',
        role: UserRole.superAdmin,
      );
      expect(stats.applied, 0);
      expect(stats.rejected, 1);
      expect(stats.rejectedReasons['PROTECTED_ACCOUNT'], 1);
      final row = (await db.db.query(
        'users',
        where: 'id = ?',
        whereArgs: <Object?>[server['id']],
      ))
          .single;
      expect(row['role'], 'superAdmin');
      expect(row['is_active'], 1);
      expect(row['deleted_at'], isNull);
    });

    test('the server device cannot be revoked', () async {
      hub.registerDevice(hub.deviceId, 'server');
      expect(hub.revokeDevice(hub.deviceId), 0);
      expect(hub.devices.any((d) => d['deviceId'] == hub.deviceId), isTrue);
    });
  });

  group('push hardening', () {
    test('rejects unknown tables, unknown columns and secrets', () async {
      final stats = await hub.applyPushChanges(
        <dynamic>[
          <String, dynamic>{
            'table': 'settings',
            'row': <String, dynamic>{'key': 'x', 'value': 'y'},
          },
          <String, dynamic>{
            'table': 'products',
            'row': <String, dynamic>{
              'id': 1,
              'name': 'قلم',
              'evil': 1,
              'created_at': '2026-12-24T10:00:00.000',
              'updated_at': '2026-12-24T10:00:00.000',
            },
          },
          <String, dynamic>{
            'table': 'users',
            'row': <String, dynamic>{
              'id': 5,
              'username': 'x',
              'password_hash': 'h',
              'created_at': '2026-12-24T10:00:00.000',
              'updated_at': '2026-12-24T10:00:00.000',
            },
          },
        ],
        deviceId: 'dev-a',
        role: UserRole.superAdmin,
      );
      expect(stats.applied, 0);
      expect(stats.rejected, 3);
      expect(stats.rejectedReasons.containsKey('UNKNOWN_TABLE'), isTrue);
      expect(stats.rejectedReasons.containsKey('UNKNOWN_COLUMN:evil'), isTrue);
      expect(stats.rejectedReasons.containsKey('FORBIDDEN_COLUMN:password_hash'), isTrue);
    });

    test('a branch-bound device cannot write outside its branch', () async {
      await db.db.insert('branches', <String, Object?>{
        'id': 2,
        'name': 'فرع 2',
        'code': 'B2',
        'is_active': 1,
        'created_at': '2026-12-24T10:00:00.000',
        'updated_at': '2026-12-24T10:00:00.000',
      });
      final stats = await hub.applyPushChanges(
        <dynamic>[
          <String, dynamic>{
            'table': 'sales',
            'row': <String, dynamic>{
              'id': 1,
              'invoice_number': 'INV-1',
              'subtotal': 10.0,
              'total_amount': 10.0,
              'branch_id': 2,
              'sale_date': '2026-12-24T09:00:00.000',
              'created_at': '2026-12-24T09:00:00.000',
              'updated_at': '2026-12-24T09:00:00.000',
            },
          },
        ],
        deviceId: 'dev-a',
        role: UserRole.cashier,
        branchId: 1,
      );
      expect(stats.applied, 1);
      final row = (await db.db.query(
        'sales',
        where: 'id = ?',
        whereArgs: <Object?>[1],
      ))
          .single;
      expect(row['branch_id'], 1);
    });
  });
}
