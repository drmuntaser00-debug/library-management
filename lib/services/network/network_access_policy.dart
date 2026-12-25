/// سياسة الوصول للشبكة على السيرفر: بتسمح بس للأجهزة اللي على شبكة محلية
/// خاصة (أو النطاقات اللي المدير حددها) وبترفض أي مصدر عام من الإنترنت.
class SubnetRule {
  const SubnetRule({
    required this.raw,
    required this.octets,
    required this.prefixLength,
  });

  final String raw;

  /// خانات عنوان IPv4 الأساسي (4 خانات) — null لو القاعدة مش صالحة.
  final List<int>? octets;

  /// طول البادئة من 0 لـ 32 (24 = /24، 32 = عنوان واحد).
  final int prefixLength;

  bool get isValid =>
      octets != null &&
      octets!.length == 4 &&
      prefixLength >= 0 &&
      prefixLength <= 32 &&
      octets!.every((o) => o >= 0 && o <= 255);

  bool matches(List<int> address) {
    final base = octets;
    if (base == null || address.length != 4) return false;
    var remaining = prefixLength;
    for (var i = 0; i < 4 && remaining > 0; i++) {
      final bits = remaining >= 8 ? 8 : remaining;
      final mask = bits == 8 ? 0xFF : (0xFF << (8 - bits)) & 0xFF;
      if ((base[i] & mask) != (address[i] & mask)) return false;
      remaining -= bits;
    }
    return true;
  }
}

class NetworkAccessPolicy {
  NetworkAccessPolicy._();

  /// مفتاح الإعداد في جدول settings: نطاقات العملاء المسموحة مفصولة بفاصلة.
  static const String settingKey = 'network_allowed_client_subnets';

  static List<SubnetRule> parseAllowlist(String raw) {
    final rules = <SubnetRule>[];
    for (final part in raw.split(RegExp(r'[,;\s]+'))) {
      final text = part.trim();
      if (text.isEmpty) continue;
      final rule = parseRule(text);
      if (rule != null && rule.isValid) rules.add(rule);
    }
    return rules;
  }

  static SubnetRule? parseRule(String value) {
    var text = value.trim();
    if (text.isEmpty) return null;
    var prefix = 32;
    final slash = text.indexOf('/');
    if (slash >= 0) {
      final parsedPrefix = int.tryParse(text.substring(slash + 1).trim());
      if (parsedPrefix == null || parsedPrefix < 0 || parsedPrefix > 32) return null;
      prefix = parsedPrefix;
      text = text.substring(0, slash).trim();
    }
    final parts = text.split('.');
    if (parts.length != 4) return null;
    final octets = <int>[];
    var wildcardCount = 0;
    var seenWildcard = false;
    for (final part in parts) {
      final token = part.trim();
      if (token == '*') {
        wildcardCount++;
        seenWildcard = true;
        octets.add(0);
        continue;
      }
      if (seenWildcard) return null;
      final number = int.tryParse(token);
      if (number == null || number < 0 || number > 255) return null;
      octets.add(number);
    }
    if (slash < 0 && wildcardCount > 0) {
      prefix = 32 - (8 * wildcardCount);
    }
    final rule = SubnetRule(raw: value.trim(), octets: octets, prefixLength: prefix);
    return rule.isValid ? rule : null;
  }

  static String normalizeAddress(String raw) {
    var value = raw.trim().toLowerCase();
    if (value.startsWith('::ffff:')) value = value.substring('::ffff:'.length);
    if (value == 'localhost') value = '127.0.0.1';
    return value;
  }

  static List<int>? parseIpv4(String raw) {
    final parts = normalizeAddress(raw).split('.');
    if (parts.length != 4) return null;
    final octets = <int>[];
    for (final part in parts) {
      final number = int.tryParse(part);
      if (number == null || number < 0 || number > 255) return null;
      octets.add(number);
    }
    return octets;
  }

  static bool isLoopback(String address) {
    final value = normalizeAddress(address);
    if (value == '::1') return true;
    return value == '127.0.0.1' || value.startsWith('127.');
  }

  static bool isPrivateV4(String address) {
    final octets = parseIpv4(address);
    if (octets == null) return false;
    final a = octets[0];
    final b = octets[1];
    if (a == 10) return true;
    if (a == 192 && b == 168) return true;
    if (a == 172 && b >= 16 && b <= 31) return true;
    return false;
  }

  /// هل المصدر مسموح؟
  /// - عنوان محلي (loopback) مسموح دايماً (جهاز السيرفر نفسه).
  /// - لو في قائمة نطاقات محفوظة: لازم العنوان يطابق واحد منها.
  /// - لو القائمة فاضية: أي شبكة محلية خاصة مسموحة، والشبكات العامة مرفوضة.
  static bool isAllowed(String remoteAddress, {String allowlist = ''}) {
    final normalized = normalizeAddress(remoteAddress);
    if (normalized.isEmpty) return true;
    if (isLoopback(normalized)) return true;
    final ip = parseIpv4(normalized);
    if (ip == null) return false;
    final rules = parseAllowlist(allowlist);
    if (rules.isNotEmpty) {
      for (final rule in rules) {
        if (rule.matches(ip)) return true;
      }
      return false;
    }
    return isPrivateV4(normalized);
  }
}
