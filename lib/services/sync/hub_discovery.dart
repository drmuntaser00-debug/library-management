import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'hub_login_flow.dart';
import 'lan_sync_hub.dart';

/// نتيجة البحث عن سيرفر المحل على الشبكة.
class HubDiscoveryResult {
  const HubDiscoveryResult(this.urls, {this.localNetworkBlocked = false, this.noWifi = false});

  final List<String> urls;

  /// الآيفون رافض يوصل للشبكة المحلية (صلاحية «الشبكة المحلية» مقفولة للتطبيق).
  final bool localNetworkBlocked;

  /// الجهاز مش متصل بأي شبكة محلية (واي فاي أو كابل).
  final bool noWifi;
}

/// اكتشاف تلقائي لسيرفر المحل على نفس الشبكة بطريقتين:
/// 1) UDP broadcast (سريع، بيشتغل على أندرويد والكمبيوتر).
/// 2) مسح عادي لكل عناوين الشبكة على منفذ السيرفر: بيشتغل على الآيفون من غير
///    تصريح multicast من Apple، وبيطلب صلاحية «الشبكة المحلية» أول مرة.
class HubDiscovery {
  HubDiscovery._();

  static Future<List<String>> discover({
    Duration timeout = const Duration(seconds: 2),
    int port = LanSyncHub.discoveryPort,
  }) async {
    final result = await discoverDetailed(broadcastTimeout: timeout, discoveryPort: port);
    return result.urls;
  }

  static Future<HubDiscoveryResult> discoverDetailed({
    Duration broadcastTimeout = const Duration(seconds: 2),
    int discoveryPort = LanSyncHub.discoveryPort,
    int hubPort = kDefaultHubPort,
    Future<List<String>> Function()? localAddresses,
  }) async {
    final found = <String>{};
    // الآيفون: broadcast محتاج تصريح من Apple، فبنروح على المسح على طول.
    if (!Platform.isIOS) {
      found.addAll(await _broadcast(broadcastTimeout, discoveryPort));
      if (found.isNotEmpty) return HubDiscoveryResult(found.toList());
    }
    final addresses = await (localAddresses ?? _privateAddresses)();
    if (addresses.isEmpty) return const HubDiscoveryResult(<String>[], noWifi: true);
    final sweep = await sweepSubnets(addresses, port: hubPort);
    found.addAll(sweep.urls);
    return HubDiscoveryResult(found.toList(), localNetworkBlocked: found.isEmpty && sweep.blocked);
  }

  static Future<Set<String>> _broadcast(Duration timeout, int port) async {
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
          final url = parseReply(utf8.decode(datagram.data));
          if (url != null && url.isNotEmpty) results.add(url);
        } catch (_) {}
      });
      final payload = utf8.encode(LanSyncHub.discoveryRequest);
      socket.send(payload, InternetAddress('255.255.255.255'), port);
      await Future<void>.delayed(timeout);
    } catch (_) {
      // لا شبكة/لا صلاحية — نرجع فاضي.
    } finally {
      socket?.close();
    }
    return results;
  }

  static Future<List<String>> _privateAddresses() async {
    try {
      final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: false);
      return <String>[
        for (final iface in interfaces)
          for (final a in iface.addresses)
            if (_isPrivate(a.address)) a.address,
      ];
    } catch (_) {
      return const <String>[];
    }
  }

  static bool _isPrivate(String ip) {
    final p = ip.split('.').map(int.tryParse).toList();
    if (p.length != 4 || p.any((e) => e == null)) return false;
    return p[0] == 10 || (p[0] == 192 && p[1] == 168) || (p[0] == 172 && p[1]! >= 16 && p[1]! <= 31);
  }

  /// يمسح كل عنوان في شبكة /24 لكل عنوان من عناوين الجهاز على منفذ السيرفر.
  /// [blocked] = كل المحاولات اترفضت فورًا بخطأ «مفيش طريق» (اللي الآيفون بيرجعه
  /// لما صلاحية الشبكة المحلية مقفولة).
  static Future<({List<String> urls, bool blocked})> sweepSubnets(
    List<String> addresses, {
    int port = kDefaultHubPort,
    Duration timeout = const Duration(milliseconds: 700),
    int parallel = 48,
  }) async {
    final targets = <String>[];
    for (final ip in addresses) {
      final parts = ip.split('.');
      if (parts.length != 4) continue;
      final prefix = '${parts[0]}.${parts[1]}.${parts[2]}';
      for (var i = 1; i < 255; i++) {
        final host = '$prefix.$i';
        if (host != ip) targets.add(host);
      }
      // الجهاز نفسه ممكن يكون هو السيرفر.
      targets.insert(0, ip);
    }
    final urls = <String>{};
    var attempts = 0;
    var unreachable = 0;
    var index = 0;
    Future<void> worker() async {
      while (index < targets.length) {
        final host = targets[index++];
        attempts++;
        final outcome = await probe(host, port, timeout);
        if (outcome.url != null) urls.add(outcome.url!);
        if (outcome.unreachable) unreachable++;
      }
    }

    await Future.wait(<Future<void>>[for (var i = 0; i < parallel; i++) worker()]);
    final blocked = attempts > 0 && urls.isEmpty && unreachable >= attempts * 0.9;
    return (urls: urls.toList()..sort(), blocked: blocked);
  }

  /// يسأل عنوان واحد: هل هو سيرفر المحل؟
  static Future<({String? url, bool unreachable})> probe(String host, int port, Duration timeout) async {
    Socket? socket;
    try {
      socket = await Socket.connect(host, port, timeout: timeout);
      socket.destroy();
    } on SocketException catch (e) {
      final code = e.osError?.errorCode;
      // 65 = EHOSTUNREACH على iOS/macOS، 1 = EPERM: الرفض بييجي من النظام نفسه.
      final denied = code == 65 || code == 1 || code == 13;
      return (url: null, unreachable: denied);
    } catch (_) {
      return (url: null, unreachable: false);
    }
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.getUrl(Uri(scheme: 'http', host: host, port: port, path: '/api/hub/hello')).timeout(timeout * 2);
      final response = await request.close().timeout(timeout * 2);
      final body = await utf8.decoder.bind(response).join().timeout(timeout * 2);
      if (response.statusCode == 200) {
        final url = parseReply(body);
        if (url != null) return (url: 'http://$host:$port', unreachable: false);
      }
      // سيرفر أقدم من غير /api/hub/hello: صفحة الربط /join بتأكد إنه سيرفر المحل.
      final join = await client.getUrl(Uri(scheme: 'http', host: host, port: port, path: '/join')).timeout(timeout * 2);
      final joinResponse = await join.close().timeout(timeout * 2);
      await joinResponse.drain<void>();
      if (joinResponse.statusCode == 200) return (url: 'http://$host:$port', unreachable: false);
    } catch (_) {
    } finally {
      client.close(force: true);
    }
    return (url: null, unreachable: false);
  }

  /// استخراج رابط المركز من رسالة رد المركز (أو null لو مش رسالة مركز).
  static String? parseReply(String text) {
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map && decoded['type'] == 'LIBHUB') {
        final url = decoded['url'];
        if (url is String && url.trim().isNotEmpty) return url.trim();
      }
    } catch (_) {}
    return null;
  }
}
