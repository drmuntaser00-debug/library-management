import 'app_strings.dart';
import 'strings_en.dart';

/// نصوص الحساب الأونلاين للمحل (المنصة على Appwrite).
const Map<String, String> _ar = <String, String>{
  'cloud_title': 'الحساب الأونلاين',
  'cloud_menu_sub': 'حساب المحل على المنصة، المزامنة مع السحابة، والاشتراك',
  'cloud_intro': 'اعمل حساب للمحل على المنصة عشان بياناتك تتحفظ أونلاين وتتابع محلك من أي مكان. التطبيق بيفضل شغال من غير إنترنت، وأول ما النت يرجع بيزامن.',
  'cloud_sign_in': 'تسجيل الدخول',
  'cloud_create': 'إنشاء حساب محل',
  'cloud_store_name': 'اسم المحل',
  'cloud_business': 'نوع النشاط',
  'cloud_email': 'البريد الإلكتروني',
  'cloud_password_min': 'كلمة المرور 8 حروف على الأقل',
  'cloud_required': 'الخانة دي مطلوبة',
  'cloud_offline_note': 'لو مفيش إنترنت دلوقتي، كمّل شغل عادي واعمل الحساب بعدين.',
  'cloud_signed_in': 'دخلت بحساب المحل',
  'cloud_synced': 'تمت المزامنة مع السحابة',
  'cloud_err_sync': 'ما قدرتش أزامن دلوقتي. هحاول تاني لوحدي.',
  'cloud_plan': 'الاشتراك',
  'cloud_plan_trial': 'تجربة مجانية، باقي {days} يوم',
  'cloud_plan_active': 'باقة {plan} شغالة لحد {until}',
  'cloud_plan_expired': 'الاشتراك خلص. جدّده عشان المزامنة الأونلاين تكمل.',
  'cloud_plan_unknown': 'هتظهر حالة الاشتراك أول ما الجهاز يتصل بالإنترنت',
  'cloud_last_sync': 'آخر مزامنة',
  'cloud_never': 'لسه',
  'cloud_pending': 'تغييرات مستنية ترفع',
  'cloud_sync_now': 'زامن دلوقتي',
  'cloud_sign_out': 'خروج من حساب المحل',
  'cloud_sign_out_confirm': 'الجهاز هيبطّل يزامن مع السحابة. البيانات اللي على الجهاز هتفضل زي ما هي.',
  'cloud_how':
      'لو المحل فيه تطبيق «سيرفر الشبكة»، الأحسن تدخل بحساب المحل على السيرفر بس، وهو يزامن كل الأجهزة مع السحابة.',
  'cloud_err_email_taken': 'البريد ده عليه حساب قبل كده. سجّل دخول بيه.',
  'cloud_err_bad_credentials': 'البريد أو كلمة المرور مش صح',
  'cloud_err_weak_password': 'كلمة المرور ضعيفة. استخدم 8 حروف على الأقل ومش بياناتك الشخصية.',
  'cloud_err_rate_limited': 'محاولات كتير. استنى دقيقة وجرب تاني.',
  'cloud_err_offline': 'مفيش اتصال بالإنترنت أو المنصة مش متاحة دلوقتي',
  'cloud_err_no_store': 'الحساب ده مش مربوط بمحل. اعمل حساب محل جديد.',
  'cloud_err_cloud_error': 'حصلت مشكلة في المنصة. جرب تاني بعد شوية.',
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
