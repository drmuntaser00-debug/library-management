import 'app_strings.dart';
import 'strings_en.dart';

/// نصوص شاشة «حركة المستخدمين» وتسجيل «بواسطة» (عربي/إنجليزي).
const Map<String, String> _userActivityAr = <String, String>{
  'nav_user_activity': 'حركة المستخدمين',
  'ua_title': 'حركة المستخدمين',
  'ua_subtitle': 'مين عمل إيه وامتى — من سجل التدقيق',
  'ua_all_users': 'كل المستخدمين',
  'ua_unknown': 'غير معروف',
  'ua_operations': 'عمليات',
  'ua_inserts': 'إضافة',
  'ua_updates': 'تعديل',
  'ua_deletes': 'حذف',
  'ua_last_activity': 'آخر نشاط',
  'ua_recent': 'أحدث العمليات',
  'ua_empty': 'لا توجد عمليات مسجلة بعد',
  'ua_period_all': 'كل الفترات',
  'ua_period_today': 'النهارده',
  'ua_period_week': 'آخر 7 أيام',
  'ua_period_month': 'هذا الشهر',
  'by_label': 'بواسطة',
};

const Map<String, String> _userActivityEn = <String, String>{
  'nav_user_activity': 'User activity',
  'ua_title': 'User activity',
  'ua_subtitle': 'Who did what and when — from the audit log',
  'ua_all_users': 'All users',
  'ua_unknown': 'Unknown',
  'ua_operations': 'operations',
  'ua_inserts': 'inserts',
  'ua_updates': 'updates',
  'ua_deletes': 'deletes',
  'ua_last_activity': 'Last activity',
  'ua_recent': 'Recent operations',
  'ua_empty': 'No operations recorded yet',
  'ua_period_all': 'All time',
  'ua_period_today': 'Today',
  'ua_period_week': 'Last 7 days',
  'ua_period_month': 'This month',
  'by_label': 'By',
};

String userActivityText(AppStrings strings, String key) {
  final map = identical(strings, AppStringsEn) ? _userActivityEn : _userActivityAr;
  return map[key] ?? strings.t(key);
}
