import 'app_strings.dart';
import 'strings_en.dart';

/// نصوص الحساب الأونلاين للمحل (المنصة على Appwrite).
const Map<String, String> _ar = <String, String>{
  'cloud_title': 'الحساب عبر الإنترنت',
  'cloud_menu_sub': 'حساب المحل على المنصة، المزامنة مع السحابة، والاشتراك',
  'cloud_intro': 'أنشئ حسابًا للمحل على المنصة لتُحفظ بياناتك على الإنترنت وتتابع محلك من أي مكان. يظل التطبيق يعمل دون إنترنت، ويزامن البيانات فور عودة الاتصال.',
  'cloud_sign_in': 'تسجيل الدخول',
  'cloud_create': 'إنشاء حساب محل',
  'cloud_store_name': 'اسم المحل',
  'cloud_business': 'نوع النشاط',
  'cloud_email': 'البريد الإلكتروني',
  'cloud_password_min': 'كلمة المرور 8 أحرف على الأقل',
  'cloud_required': 'هذا الحقل مطلوب',
  'cloud_offline_note': 'إن لم يتوفر الإنترنت الآن، تابع العمل كالمعتاد وأنشئ الحساب لاحقًا.',
  'cloud_signed_in': 'تم الدخول بحساب المحل',
  'cloud_synced': 'تمت المزامنة مع السحابة',
  'cloud_err_sync': 'تعذّرت المزامنة الآن، وستُعاد المحاولة تلقائيًا.',
  'cloud_plan': 'الاشتراك',
  'cloud_plan_trial': 'تجربة مجانية، متبقٍّ {days} يوم',
  'cloud_plan_active': 'الباقة {plan} مفعّلة حتى {until}',
  'cloud_plan_expired': 'انتهى الاشتراك. جدّده لتستمر المزامنة عبر الإنترنت.',
  'cloud_plan_unknown': 'تظهر حالة الاشتراك عند اتصال الجهاز بالإنترنت',
  'cloud_last_sync': 'آخر مزامنة',
  'cloud_never': 'لم تتم بعد',
  'cloud_pending': 'تغييرات في انتظار الرفع',
  'cloud_sync_now': 'زامِن الآن',
  'cloud_sign_out': 'خروج من حساب المحل',
  'cloud_sign_out_confirm': 'سيتوقف الجهاز عن المزامنة مع السحابة، وتبقى البيانات الموجودة على الجهاز كما هي.',
  'cloud_how':
      'إذا كان في المحل تطبيق «سيرفر الشبكة»، فالأفضل تسجيل الدخول بحساب المحل على السيرفر فقط، وهو يزامن كل الأجهزة مع السحابة.',
  'cloud_err_email_taken': 'هذا البريد مسجّل بحساب سابق. سجّل الدخول به.',
  'cloud_err_bad_credentials': 'البريد أو كلمة المرور غير صحيحة',
  'cloud_err_weak_password': 'كلمة المرور ضعيفة. استخدم 8 أحرف على الأقل ولا تستخدم بياناتك الشخصية.',
  'cloud_err_rate_limited': 'محاولات كثيرة. انتظر دقيقة ثم حاول مرة أخرى.',
  'cloud_err_offline': 'لا يوجد اتصال بالإنترنت أو المنصة غير متاحة الآن',
  'cloud_err_no_store': 'هذا الحساب غير مرتبط بمحل. أنشئ حساب محل جديدًا.',
  'cloud_err_cloud_error': 'حدثت مشكلة في المنصة. حاول مرة أخرى بعد قليل.',
};

const Map<String, String> _en = <String, String>{
  'cloud_title': 'Online account',
  'cloud_menu_sub': "The shop's account on the platform, cloud sync and subscription",
  'cloud_intro':
      'Create an account for your shop on the platform so your data is kept online and you can follow your shop from anywhere. The app keeps working offline and syncs once the internet is back.',
  'cloud_sign_in': 'Sign in',
  'cloud_create': 'Create a shop account',
  'cloud_store_name': 'Shop name',
  'cloud_business': 'Business type',
  'cloud_email': 'Email',
  'cloud_password_min': 'Password must be at least 8 characters',
  'cloud_required': 'This field is required',
  'cloud_offline_note': 'No internet right now? Keep working and create the account later.',
  'cloud_signed_in': 'Signed in to the shop account',
  'cloud_synced': 'Synced with the cloud',
  'cloud_err_sync': "Couldn't sync right now. I'll try again by myself.",
  'cloud_plan': 'Subscription',
  'cloud_plan_trial': 'Free trial, {days} days left',
  'cloud_plan_active': '{plan} plan active until {until}',
  'cloud_plan_expired': 'The subscription has ended. Renew it to keep online sync running.',
  'cloud_plan_unknown': 'The subscription status shows once the device is online',
  'cloud_last_sync': 'Last sync',
  'cloud_never': 'Not yet',
  'cloud_pending': 'Changes waiting to upload',
  'cloud_sync_now': 'Sync now',
  'cloud_sign_out': 'Sign out of the shop account',
  'cloud_sign_out_confirm': 'This device stops syncing with the cloud. Data on the device stays as it is.',
  'cloud_how':
      'If the shop runs the network server app, sign in to the shop account on the server only; it syncs every device with the cloud.',
  'cloud_err_email_taken': 'This email already has an account. Sign in with it.',
  'cloud_err_bad_credentials': 'Wrong email or password',
  'cloud_err_weak_password': 'The password is weak. Use at least 8 characters and avoid personal details.',
  'cloud_err_rate_limited': 'Too many tries. Wait a minute and try again.',
  'cloud_err_offline': "No internet connection, or the platform isn't reachable right now",
  'cloud_err_no_store': "This account isn't linked to a shop. Create a new shop account.",
  'cloud_err_cloud_error': 'Something went wrong on the platform. Try again shortly.',
};

String cloudText(AppStrings strings, String key) {
  final map = identical(strings, AppStringsEn) ? _en : _ar;
  return map[key] ?? strings.t(key);
}
