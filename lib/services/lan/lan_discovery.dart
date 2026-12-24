import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// منفذ بث الاكتشاف المحلي (UDP broadcast) — يعمل بدون إنترنت وبدون IP يدوي.
const int kLanDiscoveryPort = 8099;
const String kLanServiceTag = 'erp-local-v1';

class DiscoveredService {
  DiscoveredService({
    required this.name,
    required this.host,
    required this.port,
    required this.role,
    required this.lastSeen,
  });

  final String name;
  final String host;
  final int port;
  final String role;
  DateTime lastSeen;

  bool get isExpired => DateTime.now().difference(lastSeen) > const Duration(seconds: 20);

  String get label => '$name • $host:$port';

  Map<String, Object> toJson() => <String, Object>{
        'tag': kLanServiceTag,
        'name': name,
        'port': port,
        'role': role,
      };
}

/// اكتشاف تلقائي لأجهزة النظام على نفس الواي فاي:
/// خادم المنيو، الطابعة الشبكية، وموبايل الويتر — عبر بث UDP دوري
/// (بديل خفيف لـ mDNS يعمل بدون مكتبات خارجية).
class LanDiscoveryService {
  LanDiscoveryService._();

  static final LanDiscoveryService instance = LanDiscoveryService._();

  RawDatagramSocket? _socket;
  Timer? _beaconTimer;
  Timer? _sweepTimer;
  bool _running = false;
  String _name = '';
  int _port = 8080;
  String _role = 'server';
  final Map<String, DiscoveredService> _peers = <String, DiscoveredService>{};

  bool get isRunning => _running;
  String get advertisedName => _name;
  int get advertisedPort => _port;
  String get role => _role;

  List<DiscoveredService> get peers {
    _peers.removeWhere((_, value) => value.isExpired);
    final list = _peers.values.toList()
      ..sort((a, b) => a.role.compareTo(b.role));
    return list;
  }

  Future<String?> localIp() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (addr.address.startsWith('192.168.') ||
              addr.address.startsWith('10.') ||
              addr.address.startsWith('172.')) {
            return addr.address;
          }
        }
      }
    } catch (_) {}
    return null;
  }

  Future<bool> start({
    required String name,
    required int port,
    String role = 'server',
  }) async {
    await stop();
    _name = name.trim().isEmpty ? 'ERP' : name.trim();
    _port = port;
    _role = role;
    try {
      final socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        kLanDiscoveryPort,
        reuseAddress: true,
      );
      socket.broadcastEnabled = true;
      socket.listen(
        _handleEvent,
        onError: (Object _) {},
        cancelOnError: false,
      );
      _socket = socket;
      _running = true;
      _sendBeacon();
      _beaconTimer = Timer.periodic(const Duration(seconds: 5), (_) => _sendBeacon());
      _sweepTimer = Timer.periodic(const Duration(seconds: 10), (_) {
        _peers.removeWhere((_, value) => value.isExpired);
      });
      return true;
    } catch (_) {
      _socket = null;
      _running = false;
      return false;
    }
  }

  Future<void> stop() async {
    _beaconTimer?.cancel();
    _sweepTimer?.cancel();
    _beaconTimer = null;
    _sweepTimer = null;
    try {
      _socket?.close();
    } catch (_) {}
    _socket = null;
    _running = false;
  }

  void clearPeers() => _peers.clear();

  void _sendBeacon() {
    final socket = _socket;
    if (socket == null) return;
    final payload = jsonEncode(<String, Object>{
      'tag': kLanServiceTag,
      'name': _name,
      'port': _port,
      'role': _role,
    });
    final data = utf8.encode(payload);
    try {
      socket.send(data, InternetAddress('255.255.255.255'), kLanDiscoveryPort);
    } catch (_) {}
  }

  void _handleEvent(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    final socket = _socket;
    if (socket == null) return;
    final datagram = socket.receive();
    if (datagram == null) return;
    try {
      final decoded = jsonDecode(utf8.decode(datagram.data));
      if (decoded is! Map) return;
      if (decoded['tag'] != kLanServiceTag) return;
      final name = (decoded['name'] as String?)?.trim() ?? '';
      final role = (decoded['role'] as String?) ?? 'server';
      final portRaw = decoded['port'];
      final port = portRaw is num ? portRaw.toInt() : int.tryParse('$portRaw') ?? 0;
      if (name.isEmpty || port <= 0) return;
      final host = datagram.address.address;
      final key = '$role|$name|$host';
      _peers[key] = DiscoveredService(
        name: name,
        host: host,
        port: port,
        role: role,
        lastSeen: DateTime.now(),
      );
    } catch (_) {}
  }
}
