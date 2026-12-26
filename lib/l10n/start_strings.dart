import 'app_strings.dart';

/// نصوص شاشة البداية: إزاي تدخل أول مرة، من غير نت.
const Map<String, String> _ar = <String, String>{
  'start_title': 'أول مرة؟ اختر طريقة العمل',
  'start_body': 'تُنشأ الحسابات وتُحفظ في المنشأة، دون بريد إلكتروني ولا إنترنت. الحساب السحابي اختياري ويمكن ربطه لاحقًا للنسخة الأونلاين والمتجر.',
  'start_server_title': 'لدي سيرفر في المنشأة (الأفضل)',
  'start_server_1': 'على جهاز المنشأة افتح تطبيق «سيرفر الشبكة» وأنشئ حساب المدير من «المنشأة والحسابات».',
  'start_server_2': 'هنا اضغط «الاتصال بالسيرفر» وامسح رمز QR الظاهر على السيرفر، أو اكتب عنوانه.',
  'start_server_3': 'ادخل باسم المستخدم وكلمة المرور اللذين أنشأتهما على السيرفر.',
  'start_server_button': 'الاتصال بالسيرفر',
  'start_alone_title': 'هذا الجهاز وحده دون سيرفر',
  'start_alone_body': 'لمنشأة صغيرة بجهاز واحد: أنشئ حساب المدير هنا، وتُحفظ البيانات على هذا الجهاز. يمكنك ربطه بسيرفر لاحقًا.',
  'start_alone_button': 'إنشاء حساب المدير على هذا الجهاز',
  'start_staff_hint': 'موظف؟ اطلب من المدير إنشاء حساب لك على السيرفر، ثم اضغط «الاتصال بالسيرفر».',
  'start_or_server': 'أو ادخل بحسابك على سيرفر المنشأة',
  'signup_offline_note': 'يُحفظ هذا الحساب على هذا الجهاز ولا يحتاج إلى إنترنت. البريد الإلكتروني اختياري، لاستعادة كلمة المرور فقط.',
};

const Map<String, String> _en = <String, String>{
  'start_title': 'First time? Pick how you work',
  'start_body': 'Accounts are created and kept in the shop, with no email or internet. A cloud account is optional and can be linked later for the online backup and store.',
  'start_server_title': 'The shop has a server (best)',
  'start_server_1': 'On the shop computer open the "Network server" app and create the manager account under Shop and accounts.',
  'start_server_2': 'Here tap "Connect to server" and scan the QR shown on the server, or type its address.',
  'start_server_3': 'Sign in with the username and password you created on the server.',
  'start_server_button': 'Connect to server',
  'start_alone_title': 'This device on its own, no server',
  'start_alone_body': 'For a small shop with one device: create the manager account here; data is kept on this device. You can connect it to a server later.',
  'start_alone_button': 'Create the manager account on this device',
  'start_staff_hint': 'Staff? Ask the manager to create your account on the server, then tap "Connect to server".',
  'start_or_server': 'Or sign in with your account on the shop server',
  'signup_offline_note': 'This account is kept on this device and needs no internet. Email is optional, only for password recovery.',
};

String startText(AppStrings strings, String key) {
  final map = identical(strings, AppStringsEn) ? _en : _ar;
  return map[key] ?? strings.t(key);
}
