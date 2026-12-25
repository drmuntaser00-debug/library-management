import 'app_strings.dart';
import 'strings_en.dart';

/// نصوص شاشة «حساب المدير وربط الأجهزة».
const Map<String, String> _mgrAr = <String, String>{
  'mgr_title': 'حساب المدير وربط الأجهزة',
  'mgr_desc': 'تُنشأ حسابات المدير العام من تطبيق السيرفر، ويُقيَّد كل حساب مدير بجهاز واحد غير جهاز السيرفر. أول دخول من جهاز يربط الحساب به، ويُرفض أي جهاز آخر.',
  'mgr_create': 'إنشاء حساب مدير',
  'mgr_username': 'اسم المستخدم',
  'mgr_full_name': 'الاسم الكامل (اختياري)',
  'mgr_password': 'كلمة المرور',
  'mgr_save': 'حفظ',
  'mgr_cancel': 'إلغاء',
  'mgr_created': 'تم إنشاء حساب المدير',
  'mgr_username_short': 'اسم المستخدم 3 أحرف على الأقل',
  'mgr_password_short': 'كلمة المرور 6 أحرف على الأقل',
  'mgr_list_title': 'حسابات المدير',
  'mgr_empty': 'لا توجد حسابات مدير بعد',
  'mgr_bound_device': 'الجهاز المربوط: {device}',
  'mgr_unbound': 'غير مرتبط بجهاز، وأول دخول من هاتف سيربطه',
  'mgr_bound_at': 'تاريخ الربط: {date}',
  'mgr_rebind': 'إعادة ربط',
  'mgr_rebind_confirm': 'فك ربط {name}؟ أول دخول قادم من أي جهاز سيربط الجهاز الجديد.',
  'mgr_unbind': 'فك الربط وإلغاء الجلسات',
  'mgr_unbind_confirm': 'فك ربط {name} وإلغاء كل جلساته؟',
  'mgr_rebound': 'تم فك الربط — أول دخول جاي يربط الجهاز الجديد',
  'mgr_unbound_done': 'تم فك الربط وإلغاء {count} جلسة',
  'mgr_confirm': 'تأكيد',
};

const Map<String, String> _mgrEn = <String, String>{
  'mgr_title': 'Manager account & device binding',
  'mgr_desc': 'General manager accounts are created from the server app, and each manager account is bound to one device other than the server device. The first sign-in from a device binds it, and any other device is rejected.',
  'mgr_create': 'Create manager account',
  'mgr_username': 'Username',
  'mgr_full_name': 'Full name (optional)',
  'mgr_password': 'Password',
  'mgr_save': 'Save',
  'mgr_cancel': 'Cancel',
  'mgr_created': 'Manager account created',
  'mgr_username_short': 'Username must be at least 3 characters',
  'mgr_password_short': 'Password must be at least 6 characters',
  'mgr_list_title': 'Manager accounts',
  'mgr_empty': 'No manager accounts yet',
  'mgr_bound_device': 'Bound device: {device}',
  'mgr_unbound': 'Not bound to a device — the next phone sign-in binds it',
  'mgr_bound_at': 'Bound at: {date}',
  'mgr_rebind': 'Rebind',
  'mgr_rebind_confirm': 'Unbind {name}? The next sign-in from any device will bind the new device.',
  'mgr_unbind': 'Unbind and revoke sessions',
  'mgr_unbind_confirm': 'Unbind {name} and revoke all sessions?',
  'mgr_rebound': 'Unbound — the next sign-in binds the new device',
  'mgr_unbound_done': 'Unbound and revoked {count} session(s)',
  'mgr_confirm': 'Confirm',
};

String managerAccountText(AppStrings strings, String key) {
  final map = identical(strings, AppStringsEn) ? _mgrEn : _mgrAr;
  return map[key] ?? strings.t(key);
}

String managerAccountFormat(
  AppStrings strings,
  String key,
  Map<String, Object> args,
) {
  var text = managerAccountText(strings, key);
  args.forEach((name, value) {
    text = text.replaceAll('{$name}', '$value');
  });
  return text;
}
