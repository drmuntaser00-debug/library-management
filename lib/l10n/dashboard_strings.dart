import 'app_strings.dart';
import 'strings_en.dart';

/// نصوص عناصر لوحة التحكم الإخبارية (عربي/إنجليزي).
const Map<String, String> _dashboardAr = <String, String>{
  'dashboard_expenses_month': 'مصروفات الشهر',
  'dashboard_attendance_today': 'حضور اليوم',
  'dashboard_attendance_subtitle': 'من {total} موظف',
  'dashboard_revenue_daily_title': 'إيرادات آخر 7 أيام',
  'dashboard_best_products_title': 'الأكثر مبيعاً (كمية)',
  'dashboard_attendance_section_title': 'حضور الموظفين اليوم',
  'dashboard_attendance_in': 'حضور',
  'dashboard_attendance_out': 'انصراف',
  'dashboard_avg_sale': 'متوسط الفاتورة: {amount}',
};

const Map<String, String> _dashboardEn = <String, String>{
  'dashboard_expenses_month': "This month's expenses",
  'dashboard_attendance_today': 'Checked in today',
  'dashboard_attendance_subtitle': 'of {total} staff',
  'dashboard_revenue_daily_title': 'Revenue — last 7 days',
  'dashboard_best_products_title': 'Best sellers (units)',
  'dashboard_attendance_section_title': "Today's staff attendance",
  'dashboard_attendance_in': 'Check in',
  'dashboard_attendance_out': 'Check out',
  'dashboard_avg_sale': 'Average invoice: {amount}',
};

String dashboardText(AppStrings strings, String key) {
  final map = identical(strings, AppStringsEn) ? _dashboardEn : _dashboardAr;
  return map[key] ?? strings.t(key);
}

String dashboardFormat(AppStrings strings, String key, Map<String, Object> args) {
  var text = dashboardText(strings, key);
  args.forEach((name, value) {
    text = text.replaceAll('{$name}', '$value');
  });
  return text;
}
