import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/models/user.dart';
import 'package:library_management/services/sync/hub_client_mode.dart';
import 'package:library_management/services/sync/hub_permissions.dart';
import 'package:library_management/services/sync/hub_session.dart';

void main() {
  group('hub login session', () {
    test('issues and resolves a session by token', () {
      final store = HubSessionStore(ttl: const Duration(hours: 12));
      final now = DateTime(2026, 12, 24, 10);
      final token = store.issue(
        userId: 7,
        username: 'cashier1',
        role: UserRole.cashier,
        fullName: 'أحمد',
        jobTitle: 'كاشير',
        now: now,
      );
      expect(token.length, 32);
      final session = store.resolve(token, now: now.add(const Duration(hours: 1)));
      expect(session, isNotNull);
      expect(session!.username, 'cashier1');
      expect(session.role, UserRole.cashier);
      expect(session.userId, 7);
      expect(session.jobTitle, 'كاشير');
      expect(session.isExpired(now.add(const Duration(hours: 11))), isFalse);
    });

    test('expired session is rejected and removed', () {
      final store = HubSessionStore(ttl: const Duration(hours: 2));
      final now = DateTime(2026, 12, 24, 10);
      final token = store.issue(userId: 1, username: 'admin', role: UserRole.admin, now: now);
      expect(store.resolve(token, now: now.add(const Duration(hours: 3))), isNull);
      expect(store.resolve(token, now: now), isNull);
      expect(store.length, 0);
    });

    test('revoked session is rejected', () {
      final store = HubSessionStore();
      final token = store.issue(userId: 1, username: 'admin', role: UserRole.admin);
      store.revoke(token);
      expect(store.resolve(token), isNull);
    });

    test('login rejects an empty hub url before any network call', () async {
      await expectLater(
        HubClientAuth.login(hubUrl: '   ', username: 'a', password: 'b'),
        throwsA(isA<HubAuthException>().having((e) => e.message, 'message', 'HUB_URL_INVALID')),
      );
    });

    test('client config round-trips login details', () {
      const config = HubClientConfig(
        mode: HubDeviceMode.client,
        hubUrl: 'http://192.168.1.20:8090',
        token: 't0k3n',
        username: 'cashier1',
        role: 'cashier',
      );
      final decoded = HubClientConfig.decode(config.encode());
      expect(decoded.mode, HubDeviceMode.client);
      expect(decoded.role, 'cashier');
      expect(decoded.isConfigured, isTrue);
      final disconnected = decoded.copyWith(mode: HubDeviceMode.standalone, token: '');
      expect(disconnected.isClient, isFalse);
      expect(disconnected.isConfigured, isFalse);
    });
  });

  group('hub permission scoping', () {
    test('never exposes tables outside the sync entity list', () {
      expect(HubPermissions.canReadTable(UserRole.superAdmin, 'settings'), isFalse);
      expect(HubPermissions.canWriteTable(UserRole.superAdmin, 'not_a_table'), isFalse);
    });

    test('cashier can push sales and read products but cannot write stock or touch users', () {
      expect(HubPermissions.canWriteTable(UserRole.cashier, 'sales'), isTrue);
      expect(HubPermissions.canReadTable(UserRole.cashier, 'sales'), isTrue);
      expect(HubPermissions.canReadTable(UserRole.cashier, 'products'), isTrue);
      expect(HubPermissions.canWriteTable(UserRole.cashier, 'products'), isFalse);
      expect(HubPermissions.canWriteTable(UserRole.cashier, 'product_stock'), isFalse);
      expect(HubPermissions.canWriteTable(UserRole.cashier, 'users'), isFalse);
      expect(HubPermissions.canReadTable(UserRole.cashier, 'users'), isFalse);
      expect(HubPermissions.canReadTable(UserRole.cashier, 'employees'), isFalse);
    });

    test('kitchen only reads sales-side tables and cannot write users or products', () {
      expect(HubPermissions.canReadTable(UserRole.kitchen, 'sales'), isTrue);
      expect(HubPermissions.canReadTable(UserRole.kitchen, 'sale_items'), isTrue);
      expect(HubPermissions.canWriteTable(UserRole.kitchen, 'products'), isFalse);
      expect(HubPermissions.canWriteTable(UserRole.kitchen, 'users'), isFalse);
      expect(HubPermissions.canReadTable(UserRole.kitchen, 'users'), isFalse);
      expect(HubPermissions.canReadTable(UserRole.kitchen, 'debts'), isFalse);
    });

    test('admin can write operational tables but cannot manage users', () {
      expect(HubPermissions.canReadTable(UserRole.admin, 'products'), isTrue);
      expect(HubPermissions.canWriteTable(UserRole.admin, 'products'), isTrue);
      expect(HubPermissions.canReadTable(UserRole.admin, 'users'), isTrue);
      expect(HubPermissions.canWriteTable(UserRole.admin, 'users'), isFalse);
    });

    test('super admin reads and writes every exposed table', () {
      expect(HubPermissions.canReadTable(UserRole.superAdmin, 'users'), isTrue);
      expect(HubPermissions.canWriteTable(UserRole.superAdmin, 'users'), isTrue);
      expect(HubPermissions.canWriteTable(UserRole.superAdmin, 'sales'), isTrue);
    });

    test('writable tables are always a subset of readable tables', () {
      for (final role in UserRole.values) {
        final writable = HubPermissions.writableTables(role).toSet();
        final readable = HubPermissions.readableTables(role).toSet();
        expect(writable.difference(readable), isEmpty, reason: 'role ${role.name}');
      }
    });
  });
}
