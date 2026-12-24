/// توليد حمولة QR للاتصال بشبكة واي فاي (صيغة ZXing القياسية).
///
/// شبكة محمية: WIFI:T:WPA;S:<ssid>;P:<password>;;
/// شبكة مفتوحة: WIFI:T:nopass;S:<ssid>;;
class WifiQr {
  WifiQr._();

  /// تهريب الرموز الخاصة ( \ ; , : " ) حتى لا يكسر الباسوورد صيغة الكود.
  static String escape(String value) {
    return value
        .replaceAll('\\', '\\\\')
        .replaceAll(';', '\\;')
        .replaceAll(',', '\\,')
        .replaceAll(':', '\\:')
        .replaceAll('"', '\\"');
  }

  /// حمولة QR كاملة، أو نص فارغ لو اسم الشبكة فاضي.
  static String payload({required String ssid, String password = ''}) {
    final name = ssid.trim();
    if (name.isEmpty) return '';
    final pass = password;
    if (pass.trim().isEmpty) {
      return 'WIFI:T:nopass;S:${escape(name)};;';
    }
    return 'WIFI:T:WPA;S:${escape(name)};P:${escape(pass)};;';
  }

  /// هل الشبكة بدون باسوورد؟
  static bool isOpen(String password) => password.trim().isEmpty;
}
