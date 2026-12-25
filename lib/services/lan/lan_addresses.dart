import 'dart:io';

/// عناوين الشبكة المحلية (IPv4) للجهاز — تُعرض في شاشة وضع السيرفر
/// عشان الموظفين والزبائن يعرفوا العنوان اللي يفتحوا عليه.
class LanAddresses {
  LanAddresses._();

  /// يرتّب العناوين: عناوين الشبكة المحلية الخاصة (192.168/10/172) الأولى.
  static List<String> sortForDisplay(Iterable<String> raw) {
    final unique = <String>[];
    for (final value in raw) {
      final ip = value.trim();
      if (ip.isEmpty || unique.contains(ip)) continue;
      unique.add(ip);
    }
    unique.sort((a, b) {
      final pa = isPrivateV4(a) ? 0 : 1;
      final pb = isPrivateV4(b) ? 0 : 1;
      if (pa != pb) return pa - pb;
      return a.compareTo(b);
    });
    return unique;
  }

  /// هل العنوان من نطاق شبكة محلية خاص؟
  static bool isPrivateV4(String address) {
    final parts = address.split('.');
    if (parts.length != 4) return false;
    final a = int.tryParse(parts[0]);
    final b = int.tryParse(parts[1]);
    if (a == null || b == null) return false;
    if (a == 10) return true;
    if (a == 192 && b == 168) return true;
    if (a == 172 && b >= 16 && b <= 31) return true;
    return false;
  }

  /// كل عناوين الجهاز المحلية الحالية.
  static Future<List<String>> list() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
        includeLinkLocal: false,
      );
      final found = <String>[];
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (addr.isLoopback) continue;
          found.add(addr.address);
        }
      }
      return sortForDisplay(found);
    } catch (_) {
      return const <String>[];
    }
  }
}
