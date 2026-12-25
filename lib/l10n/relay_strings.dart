import 'app_strings.dart';
import 'strings_en.dart';

/// نصوص عقدة التوزيع (Relay) — تخلي موبايل الموظف يخدم الأجهزة القريبة
/// لما تغطية الواي فاي تبقى ضعيفة ويحوّل التعديلات للسيرفر الرئيسي.
const Map<String, String> _relayAr = <String, String>{
  'relay_title': 'عقدة توزيع (Relay)',
  'relay_enable': 'تشغيل عقدة التوزيع',
  'relay_desc': 'الموبايل ده يخدم الأجهزة القريبة منه: منيو الشبكة وخدمات المزامنة (push/pull) والبث اللحظي، ويحتفظ بنسخة محلية من البيانات ويحوّل التعديلات للسيرفر الرئيسي أول ما يوصله.',
  'relay_hotspot_hint': 'أندرويد مش بيقدر يكرر الواي فاي كراوتر شفاف؛ لو التغطية ضعيفة شغّل نقطة الاتصال (Hotspot) من شاشة الهاتف وخلّي الأجهزة القريبة تتصل بيها.',
  'relay_running': 'العقدة شغالة',
  'relay_stopped': 'العقدة متوقفة',
  'relay_start_failed': 'تعذر تشغيل العقدة — تأكد أن المنفذين مش مستخدمين',
  'relay_saved': 'تم حفظ إعدادات العقدة',
  'relay_url': 'عنوان العقدة للأجهزة القريبة',
  'relay_pin': 'رمز الربط (PIN)',
  'relay_copy': 'نسخ',
  'relay_copied': 'تم النسخ',
  'relay_qr_hint': 'الأجهزة القريبة تكتب العنوان والـ PIN في شاشة الربط أو تمسح الكود.',
  'relay_online': 'متصل بالسيرفر الرئيسي',
  'relay_offline': 'مش موصل بالسيرفر الرئيسي — التعديلات محفوظة وهتتبعت أول ما يرجع',
  'relay_not_configured': 'الجهاز مش مربوط بسيرفر رئيسي — العقدة شغالة محليًا وبس',
  'relay_upstream': 'السيرفر الرئيسي',
  'relay_pending': 'تعديلات مستنية الإرسال: {count}',
  'relay_downstream': 'أجهزة متصلة بالعقدة: {count}',
  'relay_last_sync': 'آخر مزامنة: {time}',
  'relay_never_synced': 'لسه ما اتزامنش',
  'relay_sync_now': 'مزامنة الآن',
  'relay_menu_url': 'رابط منيو الشبكة من العقدة',
  'relay_status': 'الحالة',
  'relay_local_copy': 'العقدة بتحتفظ بنسخة محلية كاملة من البيانات وتخدم الأجهزة القريبة منها.',
};

const Map<String, String> _relayEn = <String, String>{
  'relay_title': 'Relay node',
  'relay_enable': 'Enable relay node',
  'relay_desc': 'This phone serves nearby devices: the LAN menu, sync push/pull and the live stream, keeps a local copy of the data, and forwards changes to the main server once it is reachable.',
  'relay_hotspot_hint': 'Android cannot act as a transparent Wi-Fi repeater; if coverage is weak, turn on the phone hotspot and let nearby devices join it.',
  'relay_running': 'Relay node is running',
  'relay_stopped': 'Relay node is off',
  'relay_start_failed': 'Could not start the relay node — check that both ports are free',
  'relay_saved': 'Relay settings saved',
  'relay_url': 'Relay address for nearby devices',
  'relay_pin': 'Pairing PIN',
  'relay_copy': 'Copy',
  'relay_copied': 'Copied',
  'relay_qr_hint': 'Nearby devices enter the address and PIN in the connect screen or scan the code.',
  'relay_online': 'Connected to the main server',
  'relay_offline': 'Not connected to the main server — changes are kept and sent when it returns',
  'relay_not_configured': 'This device is not linked to a main server — the relay works locally only',
  'relay_upstream': 'Main server',
  'relay_pending': 'Changes waiting to be sent: {count}',
  'relay_downstream': 'Devices connected to the relay: {count}',
  'relay_last_sync': 'Last sync: {time}',
  'relay_never_synced': 'Not synced yet',
  'relay_sync_now': 'Sync now',
  'relay_menu_url': 'LAN menu link from the relay',
  'relay_status': 'Status',
  'relay_local_copy': 'The relay keeps a full local copy of the data and serves nearby devices.',
};

String relayText(AppStrings strings, String key) {
  final map = identical(strings, AppStringsEn) ? _relayEn : _relayAr;
  return map[key] ?? strings.t(key);
}

String relayFormat(AppStrings strings, String key, Map<String, Object> args) {
  var text = relayText(strings, key);
  args.forEach((name, value) {
    text = text.replaceAll('{$name}', '$value');
  });
  return text;
}
