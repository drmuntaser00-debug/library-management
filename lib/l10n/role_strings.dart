/// نصوص شاشات الموظفين وحساب السيرفر (عربي/إنجليزي).
/// في ملف منفصل حتى تُكتب بترميز سليم مستقل عن بقية الخرائط.
const Map<String, String> kRoleStringsAr = <String, String>{
  'nav_daily_summary': 'ملخص الوردية واليوم',
  'kpi_employees': 'الموظفون',
  'kpi_employees_active': 'على رأس العمل: {count}',
  'no_access_title': 'هذه الشاشة غير متاحة لحسابك',
  'no_access_message': 'هذه الشاشة ليست ضمن مهام حسابك. ارجع إلى شاشتك الأساسية.',
  'no_access_home': 'الرجوع لشاشتي',
  'server_only_hint': 'إعدادات النظام والشبكة والنسخ الاحتياطي في حساب السيرفر فقط',
};

const Map<String, String> kRoleStringsEn = <String, String>{
  'nav_daily_summary': 'Shift & daily summary',
  'kpi_employees': 'Employees',
  'kpi_employees_active': 'Active: {count}',
  'no_access_title': 'This screen is not available for your account',
  'no_access_message': 'This screen is not part of your work on this account. Go back to your home screen.',
  'no_access_home': 'Back to my screen',
  'server_only_hint': 'System, network and backup settings live in the server account only',
};

/// نص المفتاح في خريطة شاشات الموظفين، أو null إذا لم يكن فيها.
String? roleString(String key, {required bool english}) =>
    (english ? kRoleStringsEn : kRoleStringsAr)[key];
