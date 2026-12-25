import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/services/network/network_access_policy.dart';

void main() {
  group('NetworkAccessPolicy allowlist parsing', () {
    test('parses CIDR, wildcard and exact entries and ignores junk', () {
      final rules = NetworkAccessPolicy.parseAllowlist(
        '192.168.1.0/24, 10.0.0.*; bad-entry 172.16.5.20',
      );
      expect(rules.length, 3);
      expect(rules[0].prefixLength, 24);
      expect(rules[1].prefixLength, 24);
      expect(rules[2].prefixLength, 32);
      expect(rules[1].raw, '10.0.0.*');
      expect(NetworkAccessPolicy.parseRule('999.1.1.1'), isNull);
      expect(NetworkAccessPolicy.parseRule('192.168.1.0/40'), isNull);
      expect(NetworkAccessPolicy.parseRule('192.*.1.5'), isNull);
    });
  });

  group('NetworkAccessPolicy.isAllowed', () {
    test('default allowlist allows private LAN and loopback only', () {
      expect(NetworkAccessPolicy.isAllowed('127.0.0.1'), isTrue);
      expect(NetworkAccessPolicy.isAllowed('::1'), isTrue);
      expect(NetworkAccessPolicy.isAllowed('192.168.1.40'), isTrue);
      expect(NetworkAccessPolicy.isAllowed('10.0.0.7'), isTrue);
      expect(NetworkAccessPolicy.isAllowed('172.20.4.9'), isTrue);
      expect(NetworkAccessPolicy.isAllowed('8.8.8.8'), isFalse);
      expect(NetworkAccessPolicy.isAllowed('169.254.10.2'), isFalse);
      expect(NetworkAccessPolicy.isAllowed('::ffff:192.168.1.40'), isTrue);
    });

    test('explicit allowlist matches CIDR ranges and still allows loopback', () {
      const allowlist = '192.168.1.0/24, 192.168.50.*';
      expect(NetworkAccessPolicy.isAllowed('192.168.1.99', allowlist: allowlist), isTrue);
      expect(NetworkAccessPolicy.isAllowed('192.168.50.3', allowlist: allowlist), isTrue);
      expect(NetworkAccessPolicy.isAllowed('10.0.0.5', allowlist: allowlist), isFalse);
      expect(NetworkAccessPolicy.isAllowed('192.168.2.5', allowlist: allowlist), isFalse);
      expect(NetworkAccessPolicy.isAllowed('127.0.0.1', allowlist: allowlist), isTrue);
    });

    test('supports /12 style prefixes', () {
      const allowlist = '172.16.0.0/12';
      expect(NetworkAccessPolicy.isAllowed('172.20.1.5', allowlist: allowlist), isTrue);
      expect(NetworkAccessPolicy.isAllowed('172.31.255.1', allowlist: allowlist), isTrue);
      expect(NetworkAccessPolicy.isAllowed('172.32.0.1', allowlist: allowlist), isFalse);
    });
  });
}
