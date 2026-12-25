import 'app_strings.dart';
import 'strings_en.dart';

const Map<String, String> _passwordResetAr = <String, String>{
  'password_reset_title': 'إعادة تعيين كلمة المرور',
  'password_reset_link': 'نسيت كلمة المرور؟',
  'password_reset_device_only': 'إعادة التعيين من جهاز المدير فقط',
  'password_reset_device_only_body':
      'إعادة تعيين كلمة المرور متاحة من جهاز المدير أو السيرفر فقط. إذا كنت على جهاز موظف فاطلب من المدير إعادة تعيينها من جهازه.',
  'password_reset_note': 'المدير من جهاز السيرفر يقدر يعيد تعيين كلمة مرور أي مستخدم على هذا الجهاز.',
  'password_reset_username': 'اسم المستخدم',
  'password_reset_username_hint': 'اكتب اسم مستخدم موجود على هذا الجهاز',
  'password_reset_user_required': 'اكتب اسم المستخدم',
  'password_reset_user_not_found': 'لا يوجد مستخدم بهذا الاسم على هذا الجهاز',
  'password_reset_new_password': 'كلمة المرور الجديدة',
  'password_reset_confirm': 'تأكيد كلمة المرور الجديدة',
  'password_reset_min_length': 'كلمة المرور يجب أن تكون 6 أحرف على الأقل',
  'password_reset_mismatch': 'كلمتا المرور غير متطابقتين',
  'password_reset_submit': 'تعيين كلمة المرور',
  'password_reset_saving': 'جاري الحفظ...',
  'password_reset_success': 'تم تغيير كلمة المرور للمستخدم {user}',
  'password_reset_failed': 'تعذر تغيير كلمة المرور: {error}',
};

const Map<String, String> _passwordResetEn = <String, String>{
  'password_reset_title': 'Reset password',
  'password_reset_link': 'Forgot password?',
  'password_reset_device_only': 'Password reset is only available on the manager device',
  'password_reset_device_only_body':
      'Resetting a password works only on the manager/server device. If you are on a staff device, ask the manager to reset it from their device.',
  'password_reset_note': 'On the server device the manager can reset the password of any user on this device.',
  'password_reset_username': 'Username',
  'password_reset_username_hint': 'Enter a username that exists on this device',
  'password_reset_user_required': 'Enter the username',
  'password_reset_user_not_found': 'No user with this name exists on this device',
  'password_reset_new_password': 'New password',
  'password_reset_confirm': 'Confirm new password',
  'password_reset_min_length': 'Password must be at least 6 characters',
  'password_reset_mismatch': 'Passwords do not match',
  'password_reset_submit': 'Set password',
  'password_reset_saving': 'Saving...',
  'password_reset_success': 'Password changed for {user}',
  'password_reset_failed': 'Could not change the password: {error}',
};

String passwordResetText(AppStrings strings, String key) {
  final map = identical(strings, AppStringsEn) ? _passwordResetEn : _passwordResetAr;
  return map[key] ?? strings.t(key);
}

String passwordResetFormat(AppStrings strings, String key, Map<String, Object> args) {
  var text = passwordResetText(strings, key);
  args.forEach((name, value) {
    text = text.replaceAll('{$name}', '$value');
  });
  return text;
}
