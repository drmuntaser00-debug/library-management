import 'app_strings.dart';
import 'strings_en.dart';

/// نصوص ميزة التحديث من داخل التطبيق ومداخل القائمة الجانبية.
const Map<String, String> _updateAr = <String, String>{
  'update_title': 'تحديث التطبيق',
  'update_desc': 'يفحص آخر إصدار منشور على GitHub ويحمّل ملف التثبيت.',
  'update_check': 'فحص التحديثات',
  'update_checking': 'جارٍ فحص التحديثات...',
  'update_current_version': 'الإصدار الحالي',
  'update_latest_version': 'أحدث إصدار',
  'update_up_to_date': 'التطبيق محدّث لآخر إصدار متاح',
  'update_available': 'يوجد إصدار جديد: {version}',
  'update_notes': 'ما الجديد',
  'update_download': 'تحميل التحديث',
  'update_downloading': 'جارٍ التحميل... {percent}%',
  'update_downloaded': 'تم تحميل التحديث — اضغط على تثبيت لإكمال التثبيت',
  'update_install': 'تثبيت التحديث',
  'update_install_hint': 'بعد ما التثبيت يبدأ اضغط «تثبيت» في شاشة النظام.',
  'update_permission_title': 'السماح بتثبيت التطبيقات',
  'update_permission_body': 'افتح الإعدادات واسمح للتطبيق بتثبيت تطبيقات من هذا المصدر، ثم ارجع واضغط تثبيت.',
  'update_permission_open': 'فتح الإعدادات',
  'update_error_offline': 'لا يوجد اتصال بالإنترنت — جرّب تاني لما النت يرجع',
  'update_error_not_found': 'لسه مفيش إصدارات منشورة على GitHub',
  'update_error_no_apk': 'الإصدار المنشور مفيهوش ملف APK',
  'update_error_generic': 'تعذر فحص التحديثات: {error}',
  'update_error_download': 'فشل تحميل التحديث: {error}',
  'update_error_install': 'تعذر فتح شاشة التثبيت',
  'update_android_only': 'التثبيت من داخل التطبيق متاح على أندرويد فقط. على المنصات التانية نزّل الإصدار من صفحة GitHub.',
  'update_open_releases': 'فتح صفحة الإصدارات على GitHub',
  'drawer_notifications': 'الإشعارات والتنبيهات',
  'drawer_reminders': 'التذكيرات',
  'drawer_update': 'تحديث التطبيق',
  'drawer_about': 'عن التطبيق',
};

const Map<String, String> _updateEn = <String, String>{
  'update_title': 'Update app',
  'update_desc': 'Checks the latest release on GitHub and downloads the install file.',
  'update_check': 'Check for updates',
  'update_checking': 'Checking for updates...',
  'update_current_version': 'Current version',
  'update_latest_version': 'Latest version',
  'update_up_to_date': 'The app is up to date',
  'update_available': 'New version available: {version}',
  'update_notes': 'What is new',
  'update_download': 'Download update',
  'update_downloading': 'Downloading... {percent}%',
  'update_downloaded': 'Update downloaded — tap Install to finish',
  'update_install': 'Install update',
  'update_install_hint': 'When the installer opens, tap Install in the system screen.',
  'update_permission_title': 'Allow installing apps',
  'update_permission_body': 'Open settings and allow this app to install apps from this source, then come back and tap Install.',
  'update_permission_open': 'Open settings',
  'update_error_offline': 'No internet connection — try again when you are back online',
  'update_error_not_found': 'No releases published on GitHub yet',
  'update_error_no_apk': 'The published release has no APK file',
  'update_error_generic': 'Could not check for updates: {error}',
  'update_error_download': 'Update download failed: {error}',
  'update_error_install': 'Could not open the installer',
  'update_android_only': 'In-app install is available on Android only. On other platforms download the release from GitHub.',
  'update_open_releases': 'Open releases on GitHub',
  'drawer_notifications': 'Notifications & alerts',
  'drawer_reminders': 'Reminders',
  'drawer_update': 'Update app',
  'drawer_about': 'About',
};

String updateText(AppStrings strings, String key) {
  final map = identical(strings, AppStringsEn) ? _updateEn : _updateAr;
  return map[key] ?? strings.t(key);
}

String updateFormat(AppStrings strings, String key, Map<String, Object> args) {
  var text = updateText(strings, key);
  args.forEach((name, value) {
    text = text.replaceAll('{$name}', '$value');
  });
  return text;
}
