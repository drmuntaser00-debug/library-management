import 'app_strings.dart';
import 'strings_en.dart';

const Map<String, String> _desktopAr = <String, String>{
  'desktop_server_title': 'وضع السيرفر (كمبيوتر)',
  'desktop_server_desc': 'شغّل الكمبيوتر كسيرفر المحل: مزامنة لحظية لكل الأجهزة + منيو QR والبوابة على الشبكة المحلية، والتطبيق يفضل شغال في شريط النظام.',
  'desktop_server_toggle': 'تشغيل وضع السيرفر',
  'desktop_server_running': 'وضع السيرفر شغال',
  'desktop_server_stopped': 'وضع السيرفر متوقف',
  'desktop_server_start_failed': 'تعذّر تشغيل السيرفر. تأكد أن المنفذين 8090 و8080 غير مستخدمين',
  'desktop_addresses_title': 'عناوين الجهاز على الشبكة',
  'desktop_addresses_none': 'لا يوجد عنوان شبكة. وصّل الحاسوب بالموجّه أو بشبكة الواي فاي',
  'desktop_refresh_addresses': 'تحديث العناوين',
  'desktop_hub_section': 'مركز المزامنة (الأجهزة والموظفين)',
  'desktop_hub_port': 'منفذ المزامنة',
  'desktop_hub_url': 'عنوان السيرفر',
  'desktop_menu_section': 'منيو الزبائن والبوابة (QR)',
  'desktop_menu_port': 'منفذ المنيو',
  'desktop_menu_url': 'رابط المنيو',
  'desktop_portal_url': 'رابط البوابة',
  'desktop_menu_qr_hint': 'الزبون يصور الكود يفتح المنيو على طول',
  'desktop_portal_qr_hint': 'كود البوابة (Captive Portal) — يفتح المنيو تلقائياً بعد الاتصال بالواي فاي',
  'desktop_captive_portal': 'تفعيل البوابة (Captive Portal)',
  'desktop_captive_portal_hint': 'تحتاج إلى موجّه يدعم البوابة (OpenWrt أو موجّه فنادق وسفر).',
  'desktop_opt_title': 'إعدادات النسخة المكتبية',
  'desktop_opt_start_with_windows': 'تشغيل تلقائي مع الويندوز',
  'desktop_opt_start_with_windows_hint': 'البرنامج يفتح لوحده مع بداية تشغيل الكمبيوتر.',
  'desktop_opt_close_to_tray': 'الإغلاق يصغّر لشريط النظام',
  'desktop_opt_close_to_tray_hint': 'لما تقفل النافذة السيرفر يفضل شغال في الخلفية.',
  'desktop_opt_keep_window_open': 'فتح النافذة عند التشغيل',
  'desktop_opt_keep_window_open_hint': 'لو مقفول، البرنامج يبدأ مصغّر في شريط النظام.',
  'desktop_tray_show': 'فتح النافذة',
  'desktop_tray_start': 'تشغيل وضع السيرفر',
  'desktop_tray_stop': 'إيقاف وضع السيرفر',
  'desktop_tray_quit': 'خروج كامل',
  'desktop_tray_running_tip': 'السيرفر شغال • المنفذ {port} • {devices} جهاز',
  'desktop_tray_stopped_tip': 'وضع السيرفر متوقف',
  'desktop_quit_button': 'خروج من التطبيق',
  'desktop_quit_confirm': 'إغلاق البرنامج بالكامل؟ سيتوقف السيرفر.',
  'desktop_open_full_hub': 'شاشة وضع السيرفر والموظف الكاملة',
  'desktop_devices_section': 'الأجهزة المتصلة على السيرفر',
  'desktop_saved': 'تم الحفظ',
  'desktop_save_failed': 'تعذر الحفظ',
  'desktop_startup_failed': 'تعذر تغيير إعداد التشغيل التلقائي',
  'desktop_scan_desktop_unsupported': 'المسح بالكاميرا متاح على الموبايل فقط — اكتب الباركود في الخانة.',
};

const Map<String, String> _desktopEn = <String, String>{
  'desktop_server_title': 'Server mode (desktop)',
  'desktop_server_desc': 'Run this computer as the shop server: live sync for every device plus the QR menu and captive portal on the local network, while the app keeps running in the system tray.',
  'desktop_server_toggle': 'Enable server mode',
  'desktop_server_running': 'Server mode is running',
  'desktop_server_stopped': 'Server mode is stopped',
  'desktop_server_start_failed': 'Could not start the server — check that ports 8090 and 8080 are free',
  'desktop_addresses_title': 'This computer on the network',
  'desktop_addresses_none': 'No network address — connect the computer to the router or Wi-Fi',
  'desktop_refresh_addresses': 'Refresh addresses',
  'desktop_hub_section': 'Sync hub (devices and staff)',
  'desktop_hub_port': 'Sync port',
  'desktop_hub_url': 'Server URL',
  'desktop_menu_section': 'Customer menu and portal (QR)',
  'desktop_menu_port': 'Menu port',
  'desktop_menu_url': 'Menu URL',
  'desktop_portal_url': 'Portal URL',
  'desktop_menu_qr_hint': 'Customers scan this code to open the menu directly',
  'desktop_portal_qr_hint': 'Captive portal code — opens the menu automatically after joining Wi-Fi',
  'desktop_captive_portal': 'Enable captive portal',
  'desktop_captive_portal_hint': 'Needs a router that supports a captive portal (OpenWrt or a hotel/travel router).',
  'desktop_opt_title': 'Desktop app options',
  'desktop_opt_start_with_windows': 'Start with Windows',
  'desktop_opt_start_with_windows_hint': 'The app opens by itself when the computer starts.',
  'desktop_opt_close_to_tray': 'Closing the window minimizes to the tray',
  'desktop_opt_close_to_tray_hint': 'The server keeps running in the background when the window is closed.',
  'desktop_opt_keep_window_open': 'Show the window at launch',
  'desktop_opt_keep_window_open_hint': 'When off, the app starts minimized in the system tray.',
  'desktop_tray_show': 'Open window',
  'desktop_tray_start': 'Start server mode',
  'desktop_tray_stop': 'Stop server mode',
  'desktop_tray_quit': 'Quit',
  'desktop_tray_running_tip': 'Server running • port {port} • {devices} device(s)',
  'desktop_tray_stopped_tip': 'Server mode is off',
  'desktop_quit_button': 'Quit the app',
  'desktop_quit_confirm': 'Quit the app completely? The server will stop.',
  'desktop_open_full_hub': 'Open the full server & staff mode screen',
  'desktop_devices_section': 'Devices connected to the server',
  'desktop_saved': 'Saved',
  'desktop_save_failed': 'Could not save',
  'desktop_startup_failed': 'Could not change the start with Windows setting',
  'desktop_scan_desktop_unsupported': 'Camera scanning works on phones only — type the barcode in the field.',
};

String desktopServerText(AppStrings strings, String key) {
  final map = identical(strings, AppStringsEn) ? _desktopEn : _desktopAr;
  return map[key] ?? strings.t(key);
}

String desktopServerFormat(
  AppStrings strings,
  String key,
  Map<String, Object> args,
) {
  var text = desktopServerText(strings, key);
  args.forEach((name, value) {
    text = text.replaceAll('{$name}', '$value');
  });
  return text;
}
