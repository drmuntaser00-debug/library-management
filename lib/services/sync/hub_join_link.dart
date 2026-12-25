import 'hub_client_mode.dart';
import 'hub_login_flow.dart';

/// نتيجة قراءة رابط ربط السيرفر: عنوان السيرفر + رمز PIN.
class HubJoinTarget {
  const HubJoinTarget({required this.hubUrl, this.pin = ''});

  final String hubUrl;
  final String pin;

  @override
  String toString() => 'HubJoinTarget($hubUrl, pin: $pin)';
}

String _trimSlashes(String value) => value.trim().replaceAll(RegExp(r'/+$'), '');

/// رابط HTTP لصفحة الربط على السيرفر: http://<ip>:8090/join?pin=<pin>
String buildHubJoinUrl(String hubUrl, String pin) {
  final base = _trimSlashes(hubUrl);
  if (base.isEmpty) return '';
  final safePin = pin.trim();
  if (safePin.isEmpty) return '$base/join';
  return '$base/join?pin=${Uri.encodeQueryComponent(safePin)}';
}

/// رابط التطبيق المباشر لفتح وضع الموظف بالعنوان والـ PIN:
/// pallylm://hub?url=<url>&pin=<pin>
String buildHubAppDeepLink(String hubUrl, String pin) {
  final query = <String, String>{
    'url': _trimSlashes(hubUrl),
    if (pin.trim().isNotEmpty) 'pin': pin.trim(),
  };
  return Uri(scheme: 'pallylm', host: 'hub', queryParameters: query).toString();
}

/// يحاول قراءة أي من:
/// - pallylm://hub?url=<url>&pin=<pin>
/// - http://<ip>:8090/join?pin=<pin>
///
/// يرجع null لو الرابط مش رابط ربط صالح.
HubJoinTarget? parseHubJoinLink(String? raw) {
  final text = (raw ?? '').trim();
  if (text.isEmpty) return null;
  final uri = Uri.tryParse(text);
  if (uri == null) return null;
  final scheme = uri.scheme.toLowerCase();
  if (scheme == 'pallylm') {
    if (uri.host.toLowerCase() != 'hub') return null;
    final rawUrl = (uri.queryParameters['url'] ?? uri.queryParameters['hub'] ?? '').trim();
    if (rawUrl.isEmpty) return null;
    final hubUrl = normalizeHubUrl(rawUrl);
    if (hubUrl.isEmpty) return null;
    return HubJoinTarget(hubUrl: hubUrl, pin: (uri.queryParameters['pin'] ?? '').trim());
  }
  if (scheme == 'http' || scheme == 'https') {
    if (uri.host.isEmpty) return null;
    final path = uri.path.replaceAll(RegExp(r'/+$'), '');
    if (!path.endsWith('/join')) return null;
    var basePath = path.substring(0, path.length - '/join'.length);
    if (basePath == '/') basePath = '';
    final baseUri = Uri(
      scheme: uri.scheme,
      userInfo: uri.userInfo.isEmpty ? null : uri.userInfo,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: basePath,
    );
    final base = _trimSlashes(baseUri.toString());
    if (base.isEmpty) return null;
    return HubJoinTarget(
      hubUrl: normalizeHubUrl(base),
      pin: (uri.queryParameters['pin'] ?? '').trim(),
    );
  }
  return null;
}

/// يقرأ مدخل المستخدم في خانة عنوان السيرفر: سواء رابط /join أو رابط
/// pallylm أو عنوان عادي.
HubJoinTarget resolveHubJoinInput(String raw) {
  final parsed = parseHubJoinLink(raw);
  if (parsed != null) return parsed;
  return HubJoinTarget(hubUrl: normalizeHubUrl(raw), pin: '');
}

/// يملأ إعدادات العميل بالعنوان والـ PIN من رابط الربط بدون المساس
/// بجلسة أو وضع الجهاز الحالي (الدخول نفسه هو اللي يحول لوضع العميل).
HubClientConfig applyHubJoinTarget(HubClientConfig current, HubJoinTarget target) {
  final url = normalizeHubUrl(target.hubUrl);
  return current.copyWith(
    hubUrl: url.isEmpty ? current.hubUrl : url,
    pin: target.pin.trim(),
  );
}
