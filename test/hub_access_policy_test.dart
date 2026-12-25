import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/models/user.dart';
import 'package:library_management/services/sync/hub_access_policy.dart';

void main() {
  group('HubAccessPolicy.decide', () {
    test('manager accounts are allowed only on the server device', () {
      for (final role in <UserRole>[
        UserRole.superAdmin,
        UserRole.admin,
      ]) {
        expect(HubAccessPolicy.isManagerRole(role), isTrue);
        expect(
          HubAccessPolicy.decide(
            isServerAccount: false,
            role: role,
            fromServerDevice: false,
          ),
          HubLoginVerdict.managerFromOtherDevice,
        );
        expect(
          HubAccessPolicy.decide(
            isServerAccount: false,
            role: role,
            fromServerDevice: true,
          ),
          HubLoginVerdict.allowed,
        );
      }
    });

    test('branch managers and staff accounts sign in from any device', () {
      expect(HubAccessPolicy.isManagerRole(UserRole.branch_manager), isFalse);
      for (final role in <UserRole>[
        UserRole.branch_manager,
        UserRole.cashier,
        UserRole.kitchen,
        UserRole.employee,
        UserRole.waiter,
      ]) {
        expect(
          HubAccessPolicy.decide(
            isServerAccount: false,
            role: role,
            fromServerDevice: false,
          ),
          HubLoginVerdict.allowed,
        );
      }
    });

    test('server account signs in only on the device running the server', () {
      expect(
        HubAccessPolicy.decide(
          isServerAccount: true,
          role: UserRole.superAdmin,
          fromServerDevice: false,
        ),
        HubLoginVerdict.serverFromOtherDevice,
      );
      expect(
        HubAccessPolicy.decide(
          isServerAccount: true,
          role: UserRole.superAdmin,
          fromServerDevice: true,
        ),
        HubLoginVerdict.allowed,
      );
    });

    test('a manager bound to this device is allowed off the server device', () {
      expect(
        HubAccessPolicy.decide(
          isServerAccount: false,
          role: UserRole.admin,
          fromServerDevice: false,
          managerDeviceAllowed: true,
        ),
        HubLoginVerdict.allowed,
      );
      expect(
        HubAccessPolicy.decide(
          isServerAccount: true,
          role: UserRole.superAdmin,
          fromServerDevice: false,
          managerDeviceAllowed: true,
        ),
        HubLoginVerdict.serverFromOtherDevice,
      );
    });

    test('error codes are stable', () {
      expect(
        HubAccessPolicy.errorCode(HubLoginVerdict.managerFromOtherDevice),
        'MANAGER_SERVER_DEVICE_ONLY',
      );
      expect(
        HubAccessPolicy.errorCode(HubLoginVerdict.serverFromOtherDevice),
        'SERVER_ACCOUNT_SERVER_DEVICE_ONLY',
      );
    });
  });

  group('HubAccessPolicy.isFromServerDevice', () {
    test('loopback and IPv4-mapped loopback count as the server device', () {
      expect(HubAccessPolicy.isLocalAddress('127.0.0.1'), isTrue);
      expect(HubAccessPolicy.isLocalAddress('::1'), isTrue);
      expect(HubAccessPolicy.isLocalAddress('::ffff:127.0.0.1'), isTrue);
      expect(HubAccessPolicy.isLocalAddress('192.168.1.20'), isFalse);
    });

    test('a LAN address is never the server device', () {
      expect(
        HubAccessPolicy.isFromServerDevice(
          remoteAddress: '192.168.1.30',
          requestDeviceId: 'abc',
          serverDeviceId: 'abc',
        ),
        isFalse,
      );
    });

    test('loopback with a different device id is not the server device', () {
      expect(
        HubAccessPolicy.isFromServerDevice(
          remoteAddress: '127.0.0.1',
          requestDeviceId: 'other',
          serverDeviceId: 'abc',
        ),
        isFalse,
      );
      expect(
        HubAccessPolicy.isFromServerDevice(
          remoteAddress: '127.0.0.1',
          requestDeviceId: 'abc',
          serverDeviceId: 'abc',
        ),
        isTrue,
      );
    });
  });
}
