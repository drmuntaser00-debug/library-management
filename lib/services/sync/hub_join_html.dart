import 'dart:convert';

import 'hub_join_link.dart';

/// صفحة ربط السيرفر (HTTP) اللي بتفتح لما الموبايل يمسح كود QR بتاع السيرفر:
/// بتعرض عنوان السيرفر ورمز PIN وزرار «افتح التطبيق» اللي بيفتح
/// pallylm://hub?url=...&pin=... ويدخّل الجهاز وضع الموظف بالحقول متعبّية.
String buildHubJoinHtml({
  required String hubUrl,
  required String pin,
  String deviceName = '',
  String storeName = '',
  bool pinValid = true,
}) {
  const esc = HtmlEscape();
  final base = hubUrl.trim().replaceAll(RegExp(r'/+$'), '');
  final safePinText = pin.trim();
  final displayName = deviceName.trim().isNotEmpty ? deviceName.trim() : storeName.trim();
  final safeHub = esc.convert(base);
  final safePin = esc.convert(safePinText);
  final safeName = esc.convert(displayName);
  final joinUrl = buildHubJoinUrl(base, safePinText);
  final safeJoinUrl = esc.convert(joinUrl);
  final deepLink = buildHubAppDeepLink(base, safePinText);
  final safeDeepLink = esc.convert(deepLink);
  final canOpen = pinValid && base.isNotEmpty && safePinText.isNotEmpty;
  final openHref = canOpen ? safeDeepLink : '#';
  final invalidHidden = pinValid ? ' hidden' : '';
  final nameHtml = displayName.isEmpty ? '' : '<div class="name">$safeName</div>';

  final html = StringBuffer()
    ..writeln('<!DOCTYPE html>')
    ..writeln('<html lang="ar" dir="rtl">')
    ..writeln('<head>')
    ..writeln('<meta charset="utf-8">')
    ..writeln('<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">')
    ..writeln('<meta name="theme-color" content="#FF6347">')
    ..writeln('<title>الربط مع السيرفر | Connect to server</title>')
    ..writeln('<style>')
    ..writeln(':root{--primary:#FF6347;--bg:#F4F4F5;--card:#FFFFFF;--text:#0D1217;--muted:#71717A;--border:#E4E4E7;--ok:#16A34A;--danger:#DC2626;}')
    ..writeln('*{box-sizing:border-box;}')
    ..writeln('body{margin:0;background:var(--bg);color:var(--text);font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Tahoma,Arial,sans-serif;line-height:1.55;}')
    ..writeln('.wrap{max-width:480px;margin:0 auto;padding:18px 16px 36px;}')
    ..writeln('.top{display:flex;align-items:center;justify-content:space-between;margin-bottom:10px;}')
    ..writeln('.logo{width:44px;height:44px;border-radius:14px;background:var(--primary);color:#fff;display:flex;align-items:center;justify-content:center;font-weight:800;font-size:16px;}')
    ..writeln('.lang{border:1px solid var(--border);background:#fff;color:var(--text);border-radius:999px;padding:6px 12px;font-size:13px;font-weight:700;}')
    ..writeln('h1{font-size:21px;margin:8px 0 4px;}')
    ..writeln('.sub{color:var(--muted);font-size:14px;margin:0 0 14px;}')
    ..writeln('.card{background:var(--card);border:1px solid var(--border);border-radius:16px;padding:14px;margin-bottom:14px;}')
    ..writeln('.label{font-size:12px;color:var(--muted);font-weight:700;margin-bottom:4px;}')
    ..writeln('.value{font-size:16px;font-weight:700;word-break:break-all;}')
    ..writeln('.pin{font-size:24px;letter-spacing:2px;}')
    ..writeln('.mono{font-family:ui-monospace,SFMono-Regular,Menlo,Consolas,monospace;direction:ltr;text-align:left;}')
    ..writeln('.row{display:flex;align-items:center;gap:8px;justify-content:space-between;margin-bottom:10px;}')
    ..writeln('.row .value{flex:1;min-width:0;}')
    ..writeln('.small{border:1px solid var(--border);background:#fff;color:var(--text);border-radius:10px;padding:7px 10px;font-size:12px;font-weight:700;white-space:nowrap;}')
    ..writeln('.primary{display:block;text-align:center;background:var(--primary);color:#fff;text-decoration:none;font-weight:800;font-size:18px;padding:16px;border-radius:16px;margin:6px 0 8px;box-shadow:0 8px 20px rgba(255,99,71,.25);}')
    ..writeln('.primary.disabled{opacity:.45;pointer-events:none;box-shadow:none;}')
    ..writeln('.note{color:var(--muted);font-size:12.5px;margin:6px 0 14px;text-align:center;}')
    ..writeln('ol{margin:0;padding-inline-start:20px;font-size:13.5px;}')
    ..writeln('ol li{margin-bottom:6px;}')
    ..writeln('.warn{background:#FEF2F2;border:1px solid #FECACA;color:var(--danger);border-radius:12px;padding:10px 12px;font-size:13px;font-weight:600;margin-bottom:12px;}')
    ..writeln('.name{font-size:14px;font-weight:700;margin-bottom:10px;}')
    ..writeln('[hidden]{display:none !important;}')
    ..writeln('</style>')
    ..writeln('</head>')
    ..writeln('<body>')
    ..writeln('<div class="wrap">')
    ..writeln('  <div class="top"><div class="logo">LM</div><button class="lang" id="langBtn" type="button">EN</button></div>')
    ..writeln('  <h1 id="title">الربط مع سيرفر المكتبة</h1>')
    ..writeln('  <p class="sub" id="subtitle">افتح التطبيق على نفس شبكة الواي فاي وادخل بحسابك — العنوان والـ PIN جاهزين.</p>')
    ..writeln('  $nameHtml')
    ..writeln('  <div class="warn" id="pinWarn"$invalidHidden>رمز PIN مش مطابق للسيرفر الحالي — خد الكود الجديد من المدير.</div>')
    ..writeln('  <div class="card">')
    ..writeln('    <div class="label" id="lblServer">عنوان السيرفر</div>')
    ..writeln('    <div class="row"><div class="value mono" id="serverValue">$safeHub</div><button class="small" id="copyUrl" type="button" data-copy="$safeHub">نسخ</button></div>')
    ..writeln('    <div class="label" id="lblPin">رمز PIN للربط</div>')
    ..writeln('    <div class="row"><div class="value pin mono" id="pinValue">$safePin</div><button class="small" id="copyPin" type="button" data-copy="$safePin">نسخ الرمز</button></div>')
    ..writeln('    <div class="label" id="lblLink">رابط الصفحة</div>')
    ..writeln('    <div class="row"><div class="value mono" style="font-size:12px;font-weight:500" id="joinValue">$safeJoinUrl</div><button class="small" id="copyLink" type="button" data-copy="$safeJoinUrl">نسخ</button></div>')
    ..writeln('  </div>')
    ..writeln('  <a id="openApp" class="primary${canOpen ? '' : ' disabled'}" href="$openHref">افتح التطبيق</a>')
    ..writeln('  <p class="note" id="openHint">لو التطبيق مش متثبت، ثبّته الأول وبعدين ارجع للصفحة دي واضغط الزر.</p>')
    ..writeln('  <div class="card">')
    ..writeln('    <div class="label" id="lblSteps">خطوات الربط</div>')
    ..writeln('    <ol id="steps">')
    ..writeln('      <li>اتأكد إن الموبايل والكمبيوتر/جهاز السيرفر على نفس شبكة الواي فاي.</li>')
    ..writeln('      <li>اضغط «افتح التطبيق» — هيفتح وضع الموظف بالعنوان والـ PIN متعبّيين.</li>')
    ..writeln('      <li>اكتب اسم المستخدم وكلمة المرور اللي عملهم المدير على السيرفر واضغط دخول.</li>')
    ..writeln('      <li>لو الزر مش فتح: افتح التطبيق يدويًا ← «دخول كموظف على سيرفر المدير» ← الصق العنوان والـ PIN.</li>')
    ..writeln('    </ol>')
    ..writeln('  </div>')
    ..writeln('  <p class="note" id="manualNote">البيانات محفوظة عندك على الجهاز ومتزامنة محليًا — مش محتاج إنترنت.</p>')
    ..writeln('</div>')
    ..writeln('<script>')
    ..writeln('var I18N={');
    ..writeln('ar:{lang:"EN",title:"الربط مع سيرفر المكتبة",subtitle:"افتح التطبيق على نفس شبكة الواي فاي وادخل بحسابك — العنوان والـ PIN جاهزين.",lblServer:"عنوان السيرفر",lblPin:"رمز PIN للربط",lblLink:"رابط الصفحة",copy:"نسخ",copyPin:"نسخ الرمز",open:"افتح التطبيق",openHint:"لو التطبيق مش متثبت، ثبّته الأول وبعدين ارجع للصفحة دي واضغط الزر.",stepsTitle:"خطوات الربط",steps:["اتأكد إن الموبايل والكمبيوتر/جهاز السيرفر على نفس شبكة الواي فاي.","اضغط «افتح التطبيق» — هيفتح وضع الموظف بالعنوان والـ PIN متعبّيين.","اكتب اسم المستخدم وكلمة المرور اللي عملهم المدير على السيرفر واضغط دخول.","لو الزر مش فتح: افتح التطبيق يدويًا ← «دخول كموظف على سيرفر المدير» ← الصق العنوان والـ PIN."],manualNote:"البيانات محفوظة عندك على الجهاز ومتزامنة محليًا — مش محتاج إنترنت.",pinWarn:"رمز PIN مش مطابق للسيرفر الحالي — خد الكود الجديد من المدير.",copied:"تم النسخ"},');
    ..writeln('en:{lang:"AR",title:"Connect to library server",subtitle:"Open the app on the same Wi-Fi and sign in with your account — the address and PIN are ready.",lblServer:"Server address",lblPin:"Pairing PIN",lblLink:"Page link",copy:"Copy",copyPin:"Copy PIN",open:"Open App",openHint:"If the app is not installed yet, install it first, then come back to this page and tap the button.",stepsTitle:"How to connect",steps:["Make sure the phone and the server device are on the same Wi-Fi network.","Tap Open App — staff mode opens with the address and PIN filled in.","Enter the username and password the manager created on the server, then sign in.","If the button does not open the app: open the app manually, choose Sign in as staff on manager server, and paste the address and PIN."],manualNote:"Your data stays on the device and syncs on the local network — no internet needed.",pinWarn:"This PIN does not match the current server — ask the manager for the new code.",copied:"Copied"}');
    ..writeln('};')
    ..writeln('var current="ar";')
    ..writeln('function applyLang(l){');
    ..writeln('  current=l;var t=I18N[l];var rtl=l==="ar";');
    ..writeln('  document.documentElement.lang=l;document.documentElement.dir=rtl?"rtl":"ltr";');
    ..writeln('  document.getElementById("title").textContent=t.title;');
    ..writeln('  document.getElementById("subtitle").textContent=t.subtitle;');
    ..writeln('  document.getElementById("lblServer").textContent=t.lblServer;');
    ..writeln('  document.getElementById("lblPin").textContent=t.lblPin;');
    ..writeln('  document.getElementById("lblLink").textContent=t.lblLink;');
    ..writeln('  document.getElementById("copyUrl").textContent=t.copy;');
    ..writeln('  document.getElementById("copyPin").textContent=t.copyPin;');
    ..writeln('  document.getElementById("copyLink").textContent=t.copy;');
    ..writeln('  document.getElementById("openApp").textContent=t.open;');
    ..writeln('  document.getElementById("openHint").textContent=t.openHint;');
    ..writeln('  document.getElementById("lblSteps").textContent=t.stepsTitle;');
    ..writeln('  var ol=document.getElementById("steps");ol.innerHTML="";');
    ..writeln('  for(var i=0;i<t.steps.length;i++){var li=document.createElement("li");li.textContent=t.steps[i];ol.appendChild(li);}');
    ..writeln('  document.getElementById("manualNote").textContent=t.manualNote;');
    ..writeln('  document.getElementById("pinWarn").textContent=t.pinWarn;');
    ..writeln('  document.getElementById("langBtn").textContent=t.lang;');
    ..writeln('}')
    ..writeln('function copyText(txt,btn){');
    ..writeln('  function done(){var old=btn.textContent;btn.textContent=I18N[current].copied;setTimeout(function(){btn.textContent=old;},1200);}');
    ..writeln('  if(navigator.clipboard&&navigator.clipboard.writeText){navigator.clipboard.writeText(txt).then(done,fallback);}else{fallback();}');
    ..writeln('  function fallback(){var ta=document.createElement("textarea");ta.value=txt;ta.style.position="fixed";ta.style.opacity="0";document.body.appendChild(ta);ta.select();try{document.execCommand("copy");}catch(e){}document.body.removeChild(ta);done();}');
    ..writeln('}')
    ..writeln('document.getElementById("langBtn").addEventListener("click",function(){applyLang(current==="ar"?"en":"ar");});');
    ..writeln('["copyUrl","copyPin","copyLink"].forEach(function(id){var b=document.getElementById(id);b.addEventListener("click",function(){copyText(b.getAttribute("data-copy")||"",b);});});');
    ..writeln('var openBtn=document.getElementById("openApp");');
    ..writeln('if(openBtn.getAttribute("href")==="#"){openBtn.addEventListener("click",function(e){e.preventDefault();});}');
    ..writeln('</script>')
    ..writeln('</body>')
    ..writeln('</html>');
  return html.toString();
}
