/// منطق QR الحضور الموحّد (نقطة واحدة ثابتة عند البوابة/الاستقبال).
class CheckinQrPayload {
  CheckinQrPayload._();

  static const String prefix = 'LIBCHECKIN:';
  static const String version = 'v1';

  static String encode(String siteId) {
    final id = siteId.trim().isEmpty ? 'main' : siteId.trim();
    return '$prefix$version:$id';
  }

  static String? decodeSiteId(String? raw) {
    final text = (raw ?? '').trim();
    if (!text.startsWith(prefix)) return null;
    final rest = text.substring(prefix.length);
    if (!rest.startsWith('$version:')) return null;
    final site = rest.substring(version.length + 1).trim();
    if (site.isEmpty) return null;
    return site;
  }

  static bool isFixedCheckin(String? raw) => decodeSiteId(raw) != null;
}

enum AttendanceCheckinDecision { checkIn, alreadyCheckedIn }

AttendanceCheckinDecision attendanceCheckinDecision({
  required bool? lastWasCheckIn,
  required DateTime? lastAt,
  required DateTime now,
}) {
  if (lastWasCheckIn == true && lastAt != null) {
    final sameDay = lastAt.year == now.year && lastAt.month == now.month && lastAt.day == now.day;
    if (sameDay) return AttendanceCheckinDecision.alreadyCheckedIn;
  }
  return AttendanceCheckinDecision.checkIn;
}

bool isOfflineShortlyAfterCheckin({
  required DateTime checkInAt,
  required DateTime leftAt,
  Duration window = const Duration(minutes: 5),
}) {
  if (leftAt.isBefore(checkInAt)) return false;
  return leftAt.difference(checkInAt) <= window;
}

class CheckinNetworkGuard {
  CheckinNetworkGuard._();

  static String? hostOf(String? hubUrl) {
    final raw = (hubUrl ?? '').trim();
    if (raw.isEmpty) return null;
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.host.isEmpty) return null;
    return uri.host;
  }

  static List<int>? _ipv4(String? raw) {
    final text = (raw ?? '').trim();
    final parts = text.split('.');
    if (parts.length != 4) return null;
    final numbers = <int>[];
    for (final part in parts) {
      final value = int.tryParse(part);
      if (value == null || value < 0 || value > 255) return null;
      numbers.add(value);
    }
    return numbers;
  }

  static bool _isIpv4(String? raw) => _ipv4(raw) != null;

  static bool sameSubnet(String a, String b) {
    final left = _ipv4(a);
    final right = _ipv4(b);
    if (left == null || right == null) return false;
    return left[0] == right[0] && left[1] == right[1] && left[2] == right[2];
  }

  static bool isOnVenueNetwork({required String? hubUrl, required String? localIp}) {
    final raw = (hubUrl ?? '').trim();
    if (raw.isEmpty) return true;
    final host = hostOf(raw);
    if (host == null) return true;
    if (!_isIpv4(host)) return true;
    if (!_isIpv4(localIp)) return false;
    return sameSubnet(host, localIp!);
  }
}

String memberDeviceBindingKey(String deviceId) =>
    'checkin_member_device_${deviceId.trim()}';

const String checkinGateSiteIdKey = 'checkin_gate_site_id';
