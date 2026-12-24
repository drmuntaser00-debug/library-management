import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/attendance_repository.dart';
import 'package:library_management/data/repositories/auth_repository.dart';
import 'package:library_management/data/repositories/settings_repository.dart';
import 'package:library_management/models/user.dart';
import 'package:library_management/services/sync/hub_session.dart';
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

  group('hub login uses only hub users table', () {
    test('accepts a manager-created user with role and branch from the row', () async {
      final created = await auth.createUser(
        username: 'cashier1',
        password: 'secret123',
        fullName: 'أحمد',
        role: UserRole.cashier,
        branchId: 1,
      );
      final session = await hub.verifyLogin(
        username: 'cashier1',
        password: 'secret123',
        deviceId: 'dev-1',
        deviceName: 'كاشير الرئيسي',
        deviceModel: 'Pixel 8',
      );
      expect(session, isNotNull);
      expect(session!.userId, created.id);
      expect(session.role, UserRole.cashier);
      expect(session.branchId, 1);
      expect(session.deviceId, 'dev-1');
      final device = hub.devices.firstWhere((d) => d['deviceId'] == 'dev-1');
      expect(device['user'], 'cashier1');
      expect(device['role'], 'cashier');
      expect(device['model'], 'Pixel 8');
      expect(device['online'], isTrue);
    });

    test('rejects wrong password, unknown user and disabled user', () async {
      await auth.createUser(username: 'cashier1', password: 'secret123', role: UserRole.cashier);
      await auth.createUser(
        username: 'disabled1',
        password: 'secret123',
        role: UserRole.admin,
        isActive: false,
      );
      expect(await hub.verifyLogin(username: 'cashier1', password: 'wrong'), isNull);
      expect(await hub.verifyLogin(username: 'ghost', password: 'secret123'), isNull);
      expect(await hub.verifyLogin(username: 'disabled1', password: 'secret123'), isNull);
    });

    test('empty users table rejects login (no auto admin login)', () async {
      expect(await hub.verifyLogin(username: 'admin', password: 'admin123'), isNull);
    });

    test('client never receives password hashes/salts in pull', () async {
      await auth.createUser(username: 'super1', password: 'secret123', role: UserRole.superAdmin);
      await auth.createUser(username: 'admin1', password: 'secret123', role: UserRole.admin);
      final adminChanges = await hub.collectChangesSince(
        DateTime.fromMillisecondsSinceEpoch(0),
        role: UserRole.admin,
      );
      final usersRows = adminChanges
          .where((c) => c['table'] == 'users')
          .map((c) => c['row'] as Map)
          .toList();
      expect(usersRows, isNotEmpty);
      for (final row in usersRows) {
        expect(row.containsKey('password_hash'), isFalse);
        expect(row.containsKey('password_salt'), isFalse);
      }
      final cashierChanges = await hub.collectChangesSince(
        DateTime.fromMillisecondsSinceEpoch(0),
        role: UserRole.cashier,
      );
      expect(cashierChanges.where((c) => c['table'] == 'users'), isEmpty);
    });
  });

  group('device binding, revoke and presence', () {
    test('session store binds sessions to device and revokes per device', () {
      final store = HubSessionStore();
      final a = store.issue(userId: 1, username: 'u1', role: UserRole.cashier, deviceId: 'dev-a');
      final b = store.issue(userId: 2, username: 'u2', role: UserRole.admin, deviceId: 'dev-b');
      expect(store.countForDevice('dev-a'), 1);
      expect(store.revokeForDevice('dev-a'), 1);
      expect(store.resolve(a), isNull);
      expect(store.resolve(b), isNotNull);
    });

    test('revoking a device removes it from list and revokes its sessions', () async {
      await auth.createUser(username: 'cashier1', password: 'secret123', role: UserRole.cashier);
      final session = await hub.verifyLogin(
        username: 'cashier1',
        password: 'secret123',
        deviceId: 'dev-1',
        deviceName: 'Phone',
      );
      expect(hub.revokeDevice('dev-1'), 1);
      expect(hub.sessions.resolve(session!.token), isNull);
      expect(hub.devices.where((d) => d['deviceId'] == 'dev-1'), isEmpty);
    });

    test('device goes offline after missed heartbeats and logs presence', () async {
      hub.registerDevice('dev-2', 'Phone', model: 'X', user: 'cashier1', role: 'cashier');
      expect(hub.devices.first['online'], isTrue);
      final later = DateTime.now().add(const Duration(minutes: 2));
      hub.sweepPresence(now: later);
      final device = hub.devices.firstWhere((d) => d['deviceId'] == 'dev-2');
      expect(device['online'], isFalse);
      expect('${device['leftAt']}'.isNotEmpty, isTrue);
      final log = device['presenceLog'] as List;
      expect(log.length, greaterThanOrEqualTo(2));
      expect(log.last['type'], 'left');
    });

    test('check-in is flagged when device goes offline shortly after', () async {
      final now = DateTime.now();
      hub.registerDevice('dev-3', 'Phone', user: 'cashier1', role: 'cashier');
      final repo = AttendanceRepository(db);
      await repo.record(
        username: 'cashier1',
        userName: 'أحمد',
        type: 'check_in',
        method: 'qr',
        at: now,
        deviceId: 'dev-3',
      );
      hub.sweepPresence(now: now.add(const Duration(minutes: 2)));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final rows = await repo.list();
      expect(rows.single.flagged, isTrue);
      expect(rows.single.flagNote, 'device_offline_after_checkin');
    });
  });
}
