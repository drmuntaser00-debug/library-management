import 'dart:convert';
import 'dart:io';

import 'network_access_policy.dart';

enum NetworkInterfaceKind { wifi, ethernet, hotspot, vpn, other }

class NetworkInterfaceInfo {
  const NetworkInterfaceInfo({
    required this.name,
    required this.kind,
    required this.addresses,
    this.suggestedGateway,
  });

  final String name;
  final NetworkInterfaceKind kind;
  final List<String> addresses;
  final String? suggestedGateway;

  bool get hasPrivateIpv4 => addresses.any(NetworkAccessPolicy.isPrivateV4);

  String? get primaryIpv4 => addresses.isEmpty ? null : addresses.first;
}

class RawInterfaceAddresses {
  const RawInterfaceAddresses(this.name, this.addresses);

  final String name;
  final List<String> addresses;
}

enum DoubleNatReason { hotspotOverUpstream, gatewayOutsideSubnet, multiplePrivateGateways }

class DoubleNatFinding {
  const DoubleNatFinding(this.reason, this.detail);

  final DoubleNatReason reason;
  final String detail;
}

class NetworkScanResult {
  const NetworkScanResult({
    required this.interfaces,
    required this.findings,
    required this.discoveredHubs,
    required this.openPorts,
    required this.isolationSuspected,
  });

  final List<NetworkInterfaceInfo> interfaces;
  final List<DoubleNatFinding> findings;
  final List<String> discoveredHubs;
  final List<String> openPorts;
  final bool isolationSuspected;
}

class NetworkDiagnostics {
  NetworkDiagnostics._();

  static const int discoveryPort = 8095;
  static const String discoveryRequest = 'LIBHUB_DISCOVER';
  static const List<int> servicePorts = <int>[8090, 8091, 8088, 8095, 8098];

  static NetworkInterfaceKind classifyName(String name) {
    final value = name.trim().toLowerCase();
    if (value.startsWith('tun') ||
        value.startsWith('tap') ||
        value.startsWith('ppp') ||
        value.startsWith('wg')) {
      return NetworkInterfaceKind.vpn;
    }
    if (value.contains('swlan') ||
        value.contains('softap') ||
        value.contains('hotspot') ||
        value == 'ap0' ||
        value.startsWith('ap')) {
      return NetworkInterfaceKind.hotspot;
    }
    if (value.startsWith('wlan') ||
        value.startsWith('wl') ||
        value.contains('wifi') ||
        value.contains('wi-fi')) {
      return NetworkInterfaceKind.wifi;
    }
    if (value.startsWith('eth') ||
        value.startsWith('en') ||
        value.startsWith('lan') ||
        value.contains('ethernet') ||
        value.startsWith('rndis') ||
        value.startsWith('usb')) {
      return NetworkInterfaceKind.ethernet;
    }
    return NetworkInterfaceKind.other;
  }

  static String? suggestGateway(String ipv4) {
    if (!NetworkAccessPolicy.isPrivateV4(ipv4)) return null;
    final parts = NetworkAccessPolicy.normalizeAddress(ipv4).split('.');
    if (parts.length != 4) return null;
    return '${parts[0]}.${parts[1]}.${parts[2]}.1';
  }

  static String? _subnet24(String ipv4) {
    final parts = NetworkAccessPolicy.normalizeAddress(ipv4).split('.');
    if (parts.length != 4) return null;
    if (int.tryParse(parts[0]) == null) return null;
    if (int.tryParse(parts[1]) == null) return null;
    if (int.tryParse(parts[2]) == null) return null;
    return '${parts[0]}.${parts[1]}.${parts[2]}.0/24';
  }

  static bool sameSubnet24(String a, String b) {
    final sa = _subnet24(a);
    final sb = _subnet24(b);
    return sa != null && sb != null && sa == sb;
  }

  /// نطاقات /24 المقترحة للسماح بها من عناوين الجهاز الحالية.
  static List<String> subnetCandidates(Iterable<String> addresses) {
    final out = <String>[];
    for (final raw in addresses) {
      final subnet = _subnet24(raw);
      if (subnet != null && !out.contains(subnet)) out.add(subnet);
    }
    return out;
  }

  static List<NetworkInterfaceInfo> buildInfos(
    Iterable<RawInterfaceAddresses> raw,
  ) {
    final infos = <NetworkInterfaceInfo>[];
    for (final item in raw) {
      final addresses = item.addresses
          .map(NetworkAccessPolicy.normalizeAddress)
          .where((a) => a.isNotEmpty && !a.startsWith('169.254.'))
          .toList();
      if (addresses.isEmpty) continue;
      var kind = classifyName(item.name);
      if ((kind == NetworkInterfaceKind.other || kind == NetworkInterfaceKind.wifi) &&
          addresses.any((a) => a.startsWith('192.168.43.'))) {
        kind = NetworkInterfaceKind.hotspot;
      }
      infos.add(NetworkInterfaceInfo(
        name: item.name,
        kind: kind,
        addresses: addresses,
        suggestedGateway: suggestGateway(addresses.first),
      ));
    }
    return infos;
  }

  /// اكتشاف حالات Double NAT / تعدد الشبكات.
  static List<DoubleNatFinding> detectDoubleNat(
    List<NetworkInterfaceInfo> interfaces, {
    Map<String, String> gateways = const <String, String>{},
  }) {
    final findings = <DoubleNatFinding>[];
    final privateIfaces = interfaces
        .where((i) => i.kind != NetworkInterfaceKind.vpn && i.hasPrivateIpv4)
        .toList();
    final hotspots =
        privateIfaces.where((i) => i.kind == NetworkInterfaceKind.hotspot).toList();
    final upstreams = privateIfaces
        .where((i) =>
            i.kind == NetworkInterfaceKind.wifi || i.kind == NetworkInterfaceKind.ethernet)
        .toList();
    if (hotspots.isNotEmpty && upstreams.isNotEmpty) {
      findings.add(DoubleNatFinding(
        DoubleNatReason.hotspotOverUpstream,
        '${hotspots.first.name} <-> ${upstreams.first.name}',
      ));
    }
    for (final entry in gateways.entries) {
      final matched = interfaces.where((i) => i.name == entry.key).toList();
      if (matched.isEmpty) continue;
      final ip = matched.first.primaryIpv4;
      if (ip == null) continue;
      if (!sameSubnet24(ip, entry.value)) {
        findings.add(DoubleNatFinding(
          DoubleNatReason.gatewayOutsideSubnet,
          '${entry.key}: $ip / ${entry.value}',
        ));
      }
    }
    final subnets = <String>{};
    for (final iface in privateIfaces) {
      final ip = iface.primaryIpv4;
      if (ip == null) continue;
      final subnet = _subnet24(ip);
      if (subnet != null) subnets.add(subnet);
    }
    if (subnets.length > 1) {
      findings.add(DoubleNatFinding(
        DoubleNatReason.multiplePrivateGateways,
        subnets.join(', '),
      ));
    }
    return findings;
  }

  static Future<List<NetworkInterfaceInfo>> listInterfaces() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
        includeLinkLocal: false,
      );
      return buildInfos(interfaces.map((iface) => RawInterfaceAddresses(
            iface.name,
            iface.addresses.map((a) => a.address).toList(),
          )));
    } catch (_) {
      return const <NetworkInterfaceInfo>[];
    }
  }

  static Future<bool> probeTcp(
    String host,
    int port, {
    Duration timeout = const Duration(milliseconds: 600),
  }) async {
    try {
      final socket = await Socket.connect(host, port, timeout: timeout);
      socket.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<List<String>> discoverHubs({
    Duration timeout = const Duration(seconds: 2),
    int port = discoveryPort,
  }) async {
    final results = <String>{};
    RawDatagramSocket? socket;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = true;
      socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        final datagram = socket?.receive();
        if (datagram == null) return;
        try {
          final text = utf8.decode(datagram.data).trim();
          if (!text.startsWith('{')) return;
          final decoded = jsonDecode(text);
          if (decoded is Map && decoded['type'] == 'LIBHUB') {
            final url = '${decoded['url'] ?? ''}'.trim();
            if (url.isNotEmpty) results.add(url);
          }
        } catch (_) {}
      });
      final payload = utf8.encode(discoveryRequest);
      final targets = <String>{'255.255.255.255'};
      for (final iface in await listInterfaces()) {
        if (iface.kind == NetworkInterfaceKind.vpn) continue;
        for (final ip in iface.addresses) {
          final parts = ip.split('.');
          if (parts.length != 4) continue;
          targets.add('${parts[0]}.${parts[1]}.${parts[2]}.255');
        }
      }
      for (final target in targets) {
        try {
          socket.send(payload, InternetAddress(target), port);
        } catch (_) {}
      }
      await Future<void>.delayed(timeout);
    } catch (_) {
      // مفيش شبكة/صلاحية — نرجع اللي اتلقى.
    } finally {
      socket?.close();
    }
    return results.toList();
  }

  /// فحص كامل: كروت الشبكة + Double NAT + السيرفرات اللي ظهرت بالبث + المنافذ.
  static Future<NetworkScanResult> scan({
    Map<String, String> gateways = const <String, String>{},
    Duration discoveryTimeout = const Duration(seconds: 2),
    bool probePorts = true,
  }) async {
    final interfaces = await listInterfaces();
    final findings = detectDoubleNat(interfaces, gateways: gateways);
    final hubs = await discoverHubs(timeout: discoveryTimeout);
    final openPorts = <String>[];
    if (probePorts) {
      for (final iface in interfaces) {
        final ip = iface.primaryIpv4;
        if (ip == null) continue;
        for (final port in servicePorts) {
          final ok = await probeTcp(ip, port, timeout: const Duration(milliseconds: 300));
          if (ok) openPorts.add('$ip:$port');
        }
      }
    }
    final hasPrivate = interfaces.any((i) => i.hasPrivateIpv4);
    return NetworkScanResult(
      interfaces: interfaces,
      findings: findings,
      discoveredHubs: hubs,
      openPorts: openPorts,
      isolationSuspected: hasPrivate && hubs.isEmpty,
    );
  }
}
