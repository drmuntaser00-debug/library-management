import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/services/network/network_diagnostics.dart';

void main() {
  group('NetworkDiagnostics.classifyName', () {
    test('classifies common interface names', () {
      expect(NetworkDiagnostics.classifyName('wlan0'), NetworkInterfaceKind.wifi);
      expect(NetworkDiagnostics.classifyName('eth0'), NetworkInterfaceKind.ethernet);
      expect(NetworkDiagnostics.classifyName('swlan0'), NetworkInterfaceKind.hotspot);
      expect(NetworkDiagnostics.classifyName('ap0'), NetworkInterfaceKind.hotspot);
      expect(NetworkDiagnostics.classifyName('tun0'), NetworkInterfaceKind.vpn);
      expect(NetworkDiagnostics.classifyName('rmnet_data0'), NetworkInterfaceKind.other);
    });
  });

  group('NetworkDiagnostics.subnetCandidates', () {
    test('suggests /24 subnets from local addresses without duplicates', () {
      expect(
        NetworkDiagnostics.subnetCandidates(<String>[
          '192.168.1.20',
          '192.168.1.30',
          '10.0.0.5',
          'bad',
        ]),
        <String>['192.168.1.0/24', '10.0.0.0/24'],
      );
    });

    test('suggestGateway only for private addresses', () {
      expect(NetworkDiagnostics.suggestGateway('192.168.1.20'), '192.168.1.1');
      expect(NetworkDiagnostics.suggestGateway('8.8.8.8'), isNull);
    });
  });

  group('NetworkDiagnostics.buildInfos', () {
    test('marks Android hotspot range as hotspot and skips link-local', () {
      final infos = NetworkDiagnostics.buildInfos(<RawInterfaceAddresses>[
        const RawInterfaceAddresses('wlan0', <String>['192.168.43.1', '169.254.1.2']),
        const RawInterfaceAddresses('eth0', <String>['10.0.0.5']),
      ]);
      expect(infos.length, 2);
      expect(infos.first.kind, NetworkInterfaceKind.hotspot);
      expect(infos.first.addresses, <String>['192.168.43.1']);
      expect(infos.first.suggestedGateway, '192.168.43.1');
      expect(infos.last.kind, NetworkInterfaceKind.ethernet);
    });
  });

  group('NetworkDiagnostics.detectDoubleNat', () {
    const wifi = NetworkInterfaceInfo(
      name: 'wlan0',
      kind: NetworkInterfaceKind.wifi,
      addresses: <String>['192.168.1.20'],
    );
    const hotspot = NetworkInterfaceInfo(
      name: 'swlan0',
      kind: NetworkInterfaceKind.hotspot,
      addresses: <String>['192.168.43.1'],
    );
    const lan = NetworkInterfaceInfo(
      name: 'eth0',
      kind: NetworkInterfaceKind.ethernet,
      addresses: <String>['192.168.2.50'],
    );

    test('hotspot over upstream', () {
      final findings = NetworkDiagnostics.detectDoubleNat(
        <NetworkInterfaceInfo>[wifi, hotspot],
      );
      expect(
        findings.any((f) => f.reason == DoubleNatReason.hotspotOverUpstream),
        isTrue,
      );
    });

    test('multiple private subnets', () {
      final findings = NetworkDiagnostics.detectDoubleNat(
        <NetworkInterfaceInfo>[wifi, lan],
      );
      expect(
        findings.any((f) => f.reason == DoubleNatReason.multiplePrivateGateways),
        isTrue,
      );
    });

    test('gateway outside subnet', () {
      final findings = NetworkDiagnostics.detectDoubleNat(
        <NetworkInterfaceInfo>[wifi],
        gateways: <String, String>{'wlan0': '10.9.0.1'},
      );
      expect(
        findings.any((f) => f.reason == DoubleNatReason.gatewayOutsideSubnet),
        isTrue,
      );
      final same = NetworkDiagnostics.detectDoubleNat(
        <NetworkInterfaceInfo>[wifi],
        gateways: <String, String>{'wlan0': '192.168.1.1'},
      );
      expect(
        same.any((f) => f.reason == DoubleNatReason.gatewayOutsideSubnet),
        isFalse,
      );
    });
  });
}
