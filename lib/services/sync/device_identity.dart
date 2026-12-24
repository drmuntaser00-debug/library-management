import 'dart:io';

/// هوية الجهاز (Device Fingerprint): معرّف ثابت + اسم + موديل/نوع الجهاز.
class DeviceIdentity {
  DeviceIdentity._();

  static const String modelKey = 'lan_sync_device_model';

  static String describeCurrent() {
    try {
      final host = Platform.localHostname.trim();
      final os = Platform.operatingSystem.trim();
      final osVersion = Platform.operatingSystemVersion.trim();
      final base = os.isEmpty ? 'device' : os;
      final hasHost = host.isNotEmpty && host.toLowerCase() != 'localhost';
      final label = hasHost ? '$base • $host' : base;
      if (osVersion.isEmpty) return sanitize(label);
      final shortVersion = osVersion.length > 40 ? osVersion.substring(0, 40) : osVersion;
      return sanitize('$label $shortVersion');
    } catch (_) {
      return 'device';
    }
  }

  static String sanitize(String? raw) {
    final text = (raw ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
    if (text.isEmpty) return 'device';
    return text.length > 80 ? text.substring(0, 80) : text;
  }
}
