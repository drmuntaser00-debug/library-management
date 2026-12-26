import 'app_strings.dart';

/// نصوص شاشة البداية: إزاي تدخل أول مرة، من غير نت.
const Map<String, String> _ar = <String, String>{
  'start_title': 'أول مرة؟ اختار طريقة الشغل',
  'start_body': 'الحسابات بتتعمل وتتحفظ في المحل، من غير إيميل ولا نت. الحساب السحابي اختياري وتقدر تربطه بعدين للنسخة الأونلاين والمتجر.',
  'start_server_title': 'عندي سيرفر في المحل (الأفضل)',
  'start_server_1': 'على جهاز المحل افتح تطبيق «سيرفر الشبكة» واعمل حساب المدير من «المحل والحسابات».',
  'start_server_2': 'هنا اضغط «الاتصال بالسيرفر» وامسح الـ QR اللي ظاهر على السيرفر، أو اكتب عنوانه.',
  'start_server_3': 'ادخل باسم المستخدم وكلمة السر اللي عملتهم على السيرفر.',
  'start_server_button': 'الاتصال بالسيرفر',
  'start_alone_title': 'الجهاز ده لوحده من غير سيرفر',
  'start_alone_body': 'لو محل صغير بجهاز واحد: اعمل حساب المدير هنا، والبيانات بتتحفظ على الجهاز ده. تقدر توصله بسيرفر بعدين.',
  'start_alone_button': 'إنشاء حساب المدير على الجهاز ده',
  'start_staff_hint': 'موظف؟ اطلب من المدير يعملك حساب على السيرفر، وبعدين اضغط «الاتصال بالسيرفر».',
  'start_or_server': 'أو ادخل بحسابك على سيرفر المحل',
  'signup_offline_note': 'الحساب ده بيتحفظ على الجهاز ده ومش محتاج نت. الإيميل اختياري، لاسترجاع كلمة السر بس.',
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
