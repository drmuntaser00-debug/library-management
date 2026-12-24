import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/models/user.dart';
import 'package:library_management/services/sync/hub_client_mode.dart';
import 'package:library_management/services/sync/hub_login_flow.dart';

void main() {
  group('normalizeHubUrl', () {
    test('adds http scheme and trims trailing slashes', () {
      expect(normalizeHubUrl('192.168.1.20:8090'), 'http://192.168.1.20:8090');
      expect(normalizeHubUrl(' http://192.168.1.20:8090/// '), 'http://192.168.1.20:8090');
      expect(normalizeHubUrl('https://hub.local/'), 'https://hub.local');
    });

    test('rejects empty or bad urls', () {
      expect(normalizeHubUrl('   '), '');
      expect(normalizeHubUrl('ftp://192.168.1.20'), '');
      expect(normalizeHubUrl('http://'), '');
    });
  });

  group('attemptHubLogin', () {
    test('returns the session on success', () async {
      const expected = HubClientSession(
        hubUrl: 'http://192.168.1.20:8090',
        token: 'tok',
        username: 'cashier1',
        role: 'cashier',
        branchId: 2,
      );
      final outcome = await attemptHubLogin(
        hubUrl: '192.168.1.20:8090',
        username: ' cashier1 ',
        password: 'secret',
        login: ({required String hubUrl, required String username, required String password}) async {
          expect(hubUrl, 'http://192.168.1.20:8090');
          expect(username, 'cashier1');
          return expected;
        },
      );
      expect(outcome.isSuccess, isTrue);
      expect(outcome.session?.token, 'tok');
      expect(outcome.session?.branchId, 2);
    });

    test('maps wrong credentials and unreachable errors', () async {
      final wrong = await attemptHubLogin(
        hubUrl: 'http://192.168.1.20:8090',
        username: 'cashier1',
        password: 'bad',
        login: ({required String hubUrl, required String username, required String password}) async {
          throw const HubAuthException('HUB_AUTH_INVALID');
        },
      );
      expect(wrong.isSuccess, isFalse);
      expect(wrong.errorKey, 'hub_login_err_wrong_credentials');

      final offline = await attemptHubLogin(
        hubUrl: 'http://192.168.1.20:8090',
        username: 'cashier1',
        password: 'secret',
        login: ({required String hubUrl, required String username, required String password}) async {
          throw Exception('socket');
        },
      );
      expect(offline.errorKey, 'hub_login_err_unreachable');
    });

    test('validates missing fields before calling the hub', () async {
      var called = false;
      Future<HubClientSession> never({
        required String hubUrl,
        required String username,
        required String password,
      }) async {
        called = true;
        throw const HubAuthException('HUB_UNREACHABLE');
      }

      final badUrl = await attemptHubLogin(hubUrl: '', username: 'a', password: 'b', login: never);
      final noUser = await attemptHubLogin(hubUrl: '10.0.0.5:8090', username: ' ', password: 'b', login: never);
      final noPass = await attemptHubLogin(hubUrl: '10.0.0.5:8090', username: 'a', password: '', login: never);
      expect(badUrl.errorKey, 'hub_login_err_invalid_url');
      expect(noUser.errorKey, 'hub_login_missing_username');
      expect(noPass.errorKey, 'hub_login_missing_password');
      expect(called, isFalse);
    });
  });

  group('userFromHubSession (role/branch from hub only)', () {
    test('uses the role and branch returned by the hub', () {
      const session = HubClientSession(
        hubUrl: 'http://192.168.1.20:8090',
        token: 't',
        username: 'cashier1',
        role: 'cashier',
        displayName: 'أحمد',
        jobTitle: 'كاشير',
        branchId: 3,
      );
      final user = userFromHubSession(session);
      expect(user.role, UserRole.cashier);
      expect(user.branchId, 3);
      expect(user.username, 'cashier1');
      expect(user.displayName, 'أحمد');
      expect(user.id, isNull);
      expect(user.passwordHash, isEmpty);
    });

    test('unknown or empty role falls back to employee, never admin', () {
      const unknown = HubClientSession(
        hubUrl: 'http://hub:8090',
        token: 't',
        username: 'x',
        role: 'owner',
      );
      const empty = HubClientSession(hubUrl: 'http://hub:8090', token: 't', username: 'y');
      expect(userFromHubSession(unknown).role, UserRole.employee);
      expect(userFromHubSession(empty).role, UserRole.employee);
    });
  });

  group('LocalAuthPolicy', () {
    test('blocks local signup/first admin in hub client mode even with empty DB', () {
      expect(LocalAuthPolicy.allowLocalSignup(hubClientConfigured: true, localUserCount: 0), isFalse);
      expect(LocalAuthPolicy.allowLocalFirstAdmin(hubClientConfigured: true, localUserCount: 0), isFalse);
    });

    test('allows first admin only on a fresh standalone device', () {
      expect(LocalAuthPolicy.allowLocalSignup(hubClientConfigured: false, localUserCount: 0), isTrue);
      expect(LocalAuthPolicy.allowLocalSignup(hubClientConfigured: false, localUserCount: 2), isFalse);
    });

    test('local login only shown when local users exist', () {
      expect(LocalAuthPolicy.showLocalLogin(hubClientConfigured: true, localUserCount: 0), isFalse);
      expect(LocalAuthPolicy.showLocalLogin(hubClientConfigured: false, localUserCount: 0), isFalse);
      expect(LocalAuthPolicy.showLocalLogin(hubClientConfigured: false, localUserCount: 1), isTrue);
    });
  });

  test('HubClientConfig round-trips hub branch and display info', () {
    const config = HubClientConfig(
      mode: HubDeviceMode.client,
      hubUrl: 'http://192.168.1.20:8090',
      token: 'tok',
      username: 'cashier1',
      role: 'cashier',
      branchId: 4,
      displayName: 'أحمد',
      jobTitle: 'كاشير',
    );
    final decoded = HubClientConfig.decode(config.encode());
    expect(decoded.branchId, 4);
    expect(decoded.displayName, 'أحمد');
    expect(decoded.jobTitle, 'كاشير');
    expect(decoded.toSession().branchId, 4);
    expect(decoded.toSession().role, 'cashier');
  });
}
