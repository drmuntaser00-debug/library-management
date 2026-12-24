/// صفحات البوابة (Captive Portal) الخاصة بسيرفر الطلبات المحلي.
///
/// البوابة تلتقط طلبات فحص الإنترنت من أندرويد وآيفون وويندوز (probe URLs)
/// وتحوّلها لصفحة صغيرة تفتح منيو الطلب تلقائياً، فيكفي الزبون يتصل بالواي فاي
/// مرة واحدة ويظهر له المنيو بدون كتابة أي رابط.

/// مسارات فحص الاتصال التي تطلبها أنظمة التشغيل لاكتشاف البوابة.
const List<String> captivePortalProbePaths = <String>[
  '/generate_204', // Android / Chrome
  '/gen_204', // Android (alternative)
  '/hotspot-detect.html', // iOS / macOS
  '/library/test/success.html', // iOS (older)
  '/connecttest.txt', // Windows
  '/ncsi.txt', // Windows NCSI
  '/canonical.html', // Firefox
  '/success.txt', // Firefox / Kindle
  '/kindle-wifi/wifistub.html', // Kindle
];

/// هل هذا المسار طلب فحص اتصال من نظام التشغيل؟
bool isCaptivePortalProbePath(String path) {
  final normalized = path.trim().toLowerCase();
  return captivePortalProbePaths.contains(normalized);
}

/// صفحة HTML بسيطة تعيد التوجيه تلقائياً إلى [menuUrl] (meta refresh + JS).
String buildPortalHtml({
  required String storeName,
  required String menuUrl,
}) {
  final safeStore = _escapeHtml(storeName);
  final safeUrl = _escapeHtml(menuUrl);
  final safeJsUrl = _escapeJs(menuUrl);
  return '''<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="refresh" content="0;url=$safeUrl">
<title>$safeStore - المنيو</title>
<style>
*{box-sizing:border-box}
body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;
font-family:'Segoe UI',Tahoma,Arial,sans-serif;background:#0f766e;color:#fff;text-align:center;padding:24px}
.box{background:rgba(255,255,255,.12);border-radius:18px;padding:28px 22px;max-width:420px;width:100%}
h1{font-size:20px;margin:0 0 8px}
p{font-size:14px;margin:0 0 18px;opacity:.9}
a{display:inline-block;background:#fff;color:#0f766e;text-decoration:none;
padding:12px 22px;border-radius:12px;font-weight:700}
</style>
</head>
<body>
<div class="box">
<h1>$safeStore</h1>
<p>جاري فتح المنيو...</p>
<a href="$safeUrl">افتح المنيو</a>
</div>
<script>window.location.replace('$safeJsUrl');</script>
</body>
</html>''';
}

String _escapeHtml(String value) {
  return value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&#39;');
}

String _escapeJs(String value) {
  return value.replaceAll('\\', '\\\\').replaceAll("'", "\\'").replaceAll('</', '<\\/');
}
