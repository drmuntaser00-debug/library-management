import 'app_strings.dart';
import 'strings_en.dart';

/// نصوص شاشة «شاشات الموظف» اللي المدير بيحدد منها كل موظف يشوف إيه.
const Map<String, String> _permAr = <String, String>{
  'perm_menu_screens': 'الشاشات المسموحة',
  'perm_title': 'شاشات {name}',
  'perm_mode_role': 'حسب الدور الوظيفي',
  'perm_mode_role_desc': 'الموظف بيشوف الشاشات الافتراضية لدوره ({role}).',
  'perm_mode_custom': 'شاشات أحددها بنفسي',
  'perm_mode_custom_desc': 'الموظف بيشوف الشاشات اللي عليها علامة بس، والسيرفر بيمنع أي بيانات تانية.',
  'perm_select_all': 'تحديد الكل',
  'perm_clear_all': 'إلغاء الكل',
  'perm_from_role': 'ابدأ من شاشات الدور',
  'perm_save': 'حفظ الشاشات',
  'perm_saved': 'اتحفظت شاشات {name}',
  'perm_none_selected': 'اختار شاشة واحدة على الأقل، أو رجّع الموظف لشاشات دوره.',
  'perm_manager_note': 'المدير العام بيشوف كل الشاشات دايماً، فمفيش تخصيص لحسابه.',
  'perm_count': '{count} شاشة',
  'perm_badge_custom': 'شاشات مخصصة',
  'perm_group_note': 'إعدادات النظام والحسابات والاشتراك للمدير العام بس.',
};

const Map<String, String> _permEn = <String, String>{
  'perm_menu_screens': 'Allowed screens',
  'perm_title': 'Screens for {name}',
  'perm_mode_role': 'By job role',
  'perm_mode_role_desc': 'This user sees the default screens of their role ({role}).',
  'perm_mode_custom': 'Screens I choose',
  'perm_mode_custom_desc':
      'This user only sees the ticked screens, and the server blocks any other data.',
  'perm_select_all': 'Select all',
  'perm_clear_all': 'Clear all',
  'perm_from_role': 'Start from role screens',
  'perm_save': 'Save screens',
  'perm_saved': 'Screens saved for {name}',
  'perm_none_selected': 'Pick at least one screen, or switch the user back to role screens.',
  'perm_manager_note': 'General managers always see every screen, so their account has no custom list.',
  'perm_count': '{count} screens',
  'perm_badge_custom': 'Custom screens',
  'perm_group_note': 'System settings, accounts and the subscription are for general managers only.',
};

String permText(AppStrings strings, String key, [Map<String, Object> args = const <String, Object>{}]) {
  final map = identical(strings, AppStringsEn) ? _permEn : _permAr;
  var text = map[key] ?? strings.t(key);
  args.forEach((name, value) => text = text.replaceAll('{$name}', '$value'));
  return text;
}
