import 'app_strings.dart';

/// نصوص الاشتراك وأكواد التفعيل.
const Map<String, String> _ar = <String, String>{
  'lic_locked_title': 'الاشتراك غير مفعّل',
  'lic_locked_needs': 'لتشغيل التطبيق على هذا الجهاز أدخل كود تفعيل، أو ابدأ التجربة المجانية لمدة 14 يومًا.',
  'lic_locked_expired': 'انتهى الاشتراك على هذا الجهاز في {date}. أدخل كودًا جديدًا لإعادة فتح التطبيق. بياناتك محفوظة كما هي.',
  'lic_locked_trial_expired': 'انتهت التجربة المجانية في {date}. أدخل كود تفعيل لمتابعة العمل. بياناتك محفوظة كما هي.',
  'lic_locked_clock': 'ساعة هذا الجهاز أقدم من آخر وقت سجّله التطبيق، فتم قفله. اضبط التاريخ والوقت تلقائيًا من إعدادات الجهاز، أو اتصل بالإنترنت ثم اضغط «تحقّق الآن».',
  'lic_locked_modified': 'نسخة التطبيق هذه معدّلة أو غير رسمية، فتم قفلها. ثبّت النسخة الرسمية من صفحة التحديثات.',
  'lic_code_label': 'كود التفعيل',
  'lic_code_hint': 'XXXXX-XXXXX-XXXXX-XXXXX',
  'lic_activate': 'فعّل',
  'lic_start_trial': 'ابدأ التجربة المجانية',
  'lic_check_now': 'تحقّق الآن',
  'lic_connect_server': 'هذا الجهاز يعمل مع سيرفر المحل',
  'lic_connect_server_sub': 'أجهزة الموظفين تعمل باشتراك سيرفر الشبكة بعد الاتصال به.',
  'lic_device': 'رقم الجهاز: {id}',
  'lic_needs_internet': 'التفعيل يحتاج اتصالًا بالإنترنت مرة واحدة، وبعدها يعمل التطبيق دون إنترنت حتى نهاية الاشتراك.',
  'lic_activated_ok': 'تم التفعيل: {plan}، {tier}.',
  'lic_trial_ok': 'بدأت التجربة المجانية حتى {date}.',
  'lic_err_INVALID_CODE': 'الكود غير صحيح أو استُخدم من قبل.',
  'lic_err_NETWORK': 'تعذّر الاتصال بالإنترنت. تأكد من الاتصال وحاول مرة أخرى.',
  'lic_err_NOT_CONFIGURED': 'نظام الاشتراكات غير مُعدّ في هذه النسخة.',
  'lic_err_BAD_SIGNATURE': 'رد السيرفر غير موثوق، فلم يتم التفعيل.',
  'lic_err_DEVICE_MISMATCH': 'الرد يخص جهازًا آخر، فلم يتم التفعيل.',
  'lic_err_REVOKED': 'هذا الاشتراك أُلغي. تواصل مع الدعم.',
  'lic_err_SERVER_ERROR': 'حدث خطأ في السيرفر. حاول بعد قليل.',
  'lic_err_BUSY': 'جارٍ تنفيذ طلب سابق، انتظر لحظة.',
  'lic_status_trial': 'تجربة مجانية',
  'lic_status_active': 'مفعّل',
  'lic_status_expired': 'منتهٍ',
  'lic_status_locked': 'غير مفعّل',
  'lic_status_dev': 'نسخة تطوير بلا اشتراك',
  'lic_via_server': 'يعمل باشتراك سيرفر المحل',
  'lic_ends_at': 'ينتهي في {date}',
  'lic_ends_never': 'مدى الحياة، بلا تاريخ انتهاء',
  'lic_plan_trial': 'تجربة',
  'lic_plan_monthly': 'شهري',
  'lic_plan_quarterly': '3 أشهر',
  'lic_plan_semiannual': '6 أشهر',
  'lic_plan_yearly': 'سنوي',
  'lic_plan_lifetime': 'مدى الحياة',
  'lic_renew_title': 'تجديد أو ترقية',
  'lic_renew_desc': 'إذا أدخلت كودًا قبل نهاية الاشتراك تُضاف مدته إلى الوقت المتبقي.',
  'lic_dev_banner': 'نسخة تطوير: الاشتراكات معطّلة لأن مفتاح التحقق غير مضاف وقت البناء.',
  'issue_title': 'إصدار أكواد التفعيل',
  'issue_desc': 'لمالك المنصة فقط. الأكواد تظهر مرة واحدة هنا، ولا يُحفظ في السيرفر إلا بصمة مشفّرة لكل كود.',
  'issue_tier': 'الباقة',
  'issue_plan': 'المدة',
  'issue_count': 'العدد',
  'issue_note': 'ملاحظة (اسم المحل مثلًا)',
  'issue_go': 'أصدر الأكواد',
  'issue_copy_all': 'نسخ الكل',
  'issue_copied': 'تم النسخ',
  'issue_once_warning': 'انسخ الأكواد الآن واحفظها في مكان آمن. لن تظهر مرة أخرى.',
  'issue_err_NOT_ADMIN': 'هذا الحساب ليس من مالكي المنصة.',
  'issue_err_LIFETIME_LIMIT': 'وصلت إلى الحد الأقصى لأكواد مدى الحياة. المتاح: {remaining}.',
  'issue_need_cloud': 'سجّل الدخول بحساب مالك المنصة أولًا من «حساب المحل الأونلاين».',
};

const Map<String, String> _en = <String, String>{
  'lic_locked_title': 'Subscription not active',
  'lic_locked_needs': 'To use the app on this device, enter an activation code or start the 14-day free trial.',
  'lic_locked_expired': 'The subscription on this device ended on {date}. Enter a new code to open the app again. Your data is kept as it is.',
  'lic_locked_trial_expired': 'The free trial ended on {date}. Enter an activation code to keep working. Your data is kept as it is.',
  'lic_locked_clock': "This device's clock is earlier than the last time the app recorded, so the app is locked. Set the date and time to automatic in the device settings, or connect to the internet and tap Check now.",
  'lic_locked_modified': 'This copy of the app was modified or is not official, so it is locked. Install the official version from the updates page.',
  'lic_code_label': 'Activation code',
  'lic_code_hint': 'XXXXX-XXXXX-XXXXX-XXXXX',
  'lic_activate': 'Activate',
  'lic_start_trial': 'Start free trial',
  'lic_check_now': 'Check now',
  'lic_connect_server': 'This device works with the shop server',
  'lic_connect_server_sub': "Staff devices use the network server's subscription once connected to it.",
  'lic_device': 'Device ID: {id}',
  'lic_needs_internet': 'Activation needs the internet once. After that the app works offline until the subscription ends.',
  'lic_activated_ok': 'Activated: {plan}, {tier}.',
  'lic_trial_ok': 'Free trial started, until {date}.',
  'lic_err_INVALID_CODE': 'The code is wrong or has already been used.',
  'lic_err_NETWORK': "Couldn't reach the internet. Check the connection and try again.",
  'lic_err_NOT_CONFIGURED': 'Subscriptions are not set up in this build.',
  'lic_err_BAD_SIGNATURE': "The server's reply couldn't be verified, so nothing was activated.",
  'lic_err_DEVICE_MISMATCH': 'The reply was for another device, so nothing was activated.',
  'lic_err_REVOKED': 'This subscription was cancelled. Please contact support.',
  'lic_err_SERVER_ERROR': 'Server error. Please try again shortly.',
  'lic_err_BUSY': 'A previous request is still running. One moment.',
  'lic_status_trial': 'Free trial',
  'lic_status_active': 'Active',
  'lic_status_expired': 'Expired',
  'lic_status_locked': 'Not active',
  'lic_status_dev': 'Development build, no subscription',
  'lic_via_server': "Uses the shop server's subscription",
  'lic_ends_at': 'Ends on {date}',
  'lic_ends_never': 'Lifetime, no end date',
  'lic_plan_trial': 'Trial',
  'lic_plan_monthly': 'Monthly',
  'lic_plan_quarterly': '3 months',
  'lic_plan_semiannual': '6 months',
  'lic_plan_yearly': 'Yearly',
  'lic_plan_lifetime': 'Lifetime',
  'lic_renew_title': 'Renew or upgrade',
  'lic_renew_desc': 'A code entered before the subscription ends adds its time to what is left.',
  'lic_dev_banner': 'Development build: subscriptions are off because the verification key was not added at build time.',
  'issue_title': 'Issue activation codes',
  'issue_desc': 'Platform owner only. Codes are shown once here; the server keeps only an encrypted fingerprint of each code.',
  'issue_tier': 'Plan tier',
  'issue_plan': 'Length',
  'issue_count': 'How many',
  'issue_note': 'Note (for example the shop name)',
  'issue_go': 'Issue codes',
  'issue_copy_all': 'Copy all',
  'issue_copied': 'Copied',
  'issue_once_warning': "Copy the codes now and keep them somewhere safe. They won't be shown again.",
  'issue_err_NOT_ADMIN': 'This account is not a platform owner.',
  'issue_err_LIFETIME_LIMIT': 'The lifetime code limit is reached. Remaining: {remaining}.',
  'issue_need_cloud': "Sign in with the platform owner's account first, from Online shop account.",
};

String licText(AppStrings strings, String key, [Map<String, Object> args = const <String, Object>{}]) {
  final map = identical(strings, AppStringsEn) ? _en : _ar;
  var text = map[key] ?? strings.t(key);
  args.forEach((name, value) => text = text.replaceAll('{$name}', '$value'));
  return text;
}

String licError(AppStrings strings, String code) {
  final key = 'lic_err_$code';
  final map = identical(strings, AppStringsEn) ? _en : _ar;
  return map.containsKey(key) ? licText(strings, key) : licText(strings, 'lic_err_SERVER_ERROR');
}

String licPlanName(AppStrings strings, String plan) {
  final key = 'lic_plan_$plan';
  final map = identical(strings, AppStringsEn) ? _en : _ar;
  return map.containsKey(key) ? licText(strings, key) : plan;
}
