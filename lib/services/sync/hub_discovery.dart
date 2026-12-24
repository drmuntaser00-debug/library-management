import 'dart:convert';
import 'dart:io';

import 'lan_sync_hub.dart';

/// اكتشاف تلقائي لمركز البيانات على نفس شبكة الواي فاي عبر UDP broadcast.
class HubDiscovery {
  HubDiscovery._();

  static Future<List<String>> discover({
    Duration timeout = const Duration(seconds: 2),
    int port = LanSyncHub.discoveryPort,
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
    return results.toList();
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
