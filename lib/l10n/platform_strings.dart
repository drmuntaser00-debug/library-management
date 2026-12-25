import 'app_strings.dart';
import 'strings_en.dart';

/// نصوص تقسيم المنصة: تطبيق SaaS (الشغل اليومي) وتطبيق «سيرفر الشبكة»
/// (الشبكة والمزامنة والأجهزة).
const Map<String, String> _ar = <String, String>{
  'printer_server_unreachable': 'تعذّر الوصول إلى سيرفر الشبكة للطباعة. تأكد أن تطبيق السيرفر يعمل وأنه على الشبكة نفسها.',
  'printer_server_no_printer': 'لا توجد طابعة مُعدّة في تطبيق سيرفر الشبكة. اضبطها من تطبيق السيرفر > الأجهزة.',
  'printer_server_failed': 'تعذّر على سيرفر الشبكة الطباعة على الطابعة. راجع الطابعة من تطبيق السيرفر.',
  'conn_title': 'الاتصال بالسيرفر',
  'conn_desc': 'يعمل هذا الجهاز مع تطبيق «سيرفر الشبكة» الذي يحتوي على البيانات والطابعات والأجهزة.',
  'conn_connected': 'متصل بالسيرفر',
  'conn_not_connected': 'هذا الجهاز غير متصل بسيرفر',
  'conn_not_connected_desc':
      'البيانات محفوظة على هذا الجهاز فقط. اتصل بالسيرفر لتعمل مع بقية الأجهزة وتطبع على طابعة المحل.',
  'conn_server': 'السيرفر',
  'conn_account': 'الحساب',
  'conn_last_sync': 'آخر مزامنة',
  'conn_never': 'لم تتم بعد',
  'conn_connect': 'اتصل بالسيرفر',
  'conn_connect_hint': 'افتح تطبيق سيرفر الشبكة > الأجهزة، وامسح رمز QR من هنا.',
  'conn_qr_invalid': 'هذا الرمز ليس رمز اتصال بالسيرفر. امسح الرمز الظاهر في تطبيق سيرفر الشبكة.',
  'conn_disconnect': 'قطع الاتصال',
  'conn_disconnect_confirm': 'سيُقطع اتصال هذا الجهاز بالسيرفر ويُسجَّل خروجك. تبقى البيانات التي لم تُزامَن بعد على الجهاز.',
  'conn_sync_now': 'زامِن الآن',
  'conn_synced': 'تمت المزامنة',
  'conn_network_moved': 'أصبحت كل إعدادات الشبكة والطابعات والكاميرات وبقية الأجهزة في تطبيق «سيرفر الشبكة».',
  'tables_qr_in_server': 'قائمة الطاولات تعمل من تطبيق سيرفر الشبكة. اطبع رموز الطاولات من هناك: الشبكة > قائمة الشبكة.',
  'sh_general_sub2': 'نوع النشاط، اللغة والمظهر، العملة والضريبة والأسعار',
  'sh_section_account': 'الاشتراك والخطة',
  'sh_license_alerts_sub': 'تنبيهات تراخيص المحل والسجلات قبل انتهائها',
  'sh_section_security': 'المستخدمون والأمان',
  'sh_users_sub2': 'الحسابات، الأدوار، والشاشات المسموحة لكل موظف',
  'sh_section_data': 'البيانات',
  'sh_export': 'التصدير والملصقات',
  'sh_export_sub': 'تصدير PDF وExcel وCSV، واستعادة نسخة، وطباعة ملصقات الباركود',
  'sh_section_connections': 'الاتصال والتكاملات',
  'sh_integrations': 'التكاملات',
  'sh_integrations_sub': 'واتساب، الفاتورة الإلكترونية، الدفع، التوصيل، وتصدير المحاسبة',
  'sh_section_app': 'التطبيق',
  'signup_business_title': 'نوع النشاط',
  'signup_business_desc': 'تُضبط الشاشات والمصطلحات والوظائف الجاهزة حسب نوع نشاطك، ويمكنك تغييره لاحقًا من الإعدادات.',
  'signup_pick_business': 'اختر نوع النشاط أولًا',
  'server_account_saas_title': 'هذا الحساب خاص بتطبيق السيرفر',
  'server_account_saas_desc':
      'يدير حساب السيرفر الشبكة والأجهزة من تطبيق «سيرفر الشبكة». سجّل الدخول هنا بحساب المدير أو الموظف.',
};

const Map<String, String> _en = <String, String>{
  'printer_server_unreachable':
      "Can't reach the network server to print. Make sure the server app is running on the same network.",
  'printer_server_no_printer': 'No printer is set up in the network server app. Set it up in the server app > Devices.',
  'printer_server_failed': "The network server couldn't print. Check the printer in the server app.",
  'conn_title': 'Server connection',
  'conn_desc': 'This device works with the network server app, which holds the data, printers and devices.',
  'conn_connected': 'Connected to the server',
  'conn_not_connected': 'This device is not connected to a server',
  'conn_not_connected_desc':
      'Data is kept on this device only. Connect to the server to work with the other devices and print on the shop printer.',
  'conn_server': 'Server',
  'conn_account': 'Account',
  'conn_last_sync': 'Last sync',
  'conn_never': 'Not yet',
  'conn_connect': 'Connect to server',
  'conn_connect_hint': 'Open the network server app > Devices, and scan the QR code from here.',
  'conn_qr_invalid': "This isn't a server connection code. Scan the code shown in the network server app.",
  'conn_disconnect': 'Disconnect',
  'conn_disconnect_confirm':
      'This disconnects the device from the server and signs out. Changes not yet synced stay on this device.',
  'conn_sync_now': 'Sync now',
  'conn_synced': 'Synced',
  'conn_network_moved': 'All network, printer, camera and device settings are now in the network server app.',
  'tables_qr_in_server': 'The table menu runs from the network server app. Print table codes there: Network > LAN menu.',
  'sh_general_sub2': 'Business type, language and look, currency, tax and prices',
  'sh_section_account': 'Subscription and plan',
  'sh_license_alerts_sub': 'Reminders before shop licences and records expire',
  'sh_section_security': 'Users and security',
  'sh_users_sub2': 'Accounts, roles and the screens each employee can see',
  'sh_section_data': 'Data',
  'sh_export': 'Export and labels',
  'sh_export_sub': 'PDF, Excel and CSV export, restore a backup, and barcode labels',
  'sh_section_connections': 'Connection and integrations',
  'sh_integrations': 'Integrations',
  'sh_integrations_sub': 'WhatsApp, e-invoice, payments, delivery and accounting export',
  'sh_section_app': 'App',
  'signup_business_title': 'Business type',
  'signup_business_desc': 'Screens, wording and ready-made job titles follow your business type. You can change it later in settings.',
  'signup_pick_business': 'Pick a business type first',
  'server_account_saas_title': 'This account belongs to the server app',
  'server_account_saas_desc':
      'The server account manages the network and devices from the network server app. Sign in here with a manager or staff account.',
};

String platformText(AppStrings strings, String key) {
  final map = identical(strings, AppStringsEn) ? _en : _ar;
  return map[key] ?? strings.t(key);
}
