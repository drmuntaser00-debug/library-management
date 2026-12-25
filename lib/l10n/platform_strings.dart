import 'app_strings.dart';
import 'strings_en.dart';

/// نصوص تقسيم المنصة: تطبيق SaaS (الشغل اليومي) وتطبيق «سيرفر الشبكة»
/// (الشبكة والمزامنة والأجهزة).
const Map<String, String> _ar = <String, String>{
  'printer_server_unreachable': 'مش قادر أوصل لسيرفر الشبكة عشان أطبع. اتأكد إن تطبيق السيرفر شغال وعلى نفس الشبكة.',
  'printer_server_no_printer': 'مفيش طابعة متظبطة في تطبيق سيرفر الشبكة. ظبطها من تطبيق السيرفر > الأجهزة.',
  'printer_server_failed': 'سيرفر الشبكة ما قدرش يطبع على الطابعة. راجع الطابعة من تطبيق السيرفر.',
  'conn_title': 'الاتصال بالسيرفر',
  'conn_desc': 'الجهاز ده بيشتغل مع تطبيق «سيرفر الشبكة» اللي فيه البيانات والطابعات والأجهزة.',
  'conn_connected': 'متصل بالسيرفر',
  'conn_not_connected': 'الجهاز ده مش متصل بسيرفر',
  'conn_not_connected_desc':
      'البيانات محفوظة على الجهاز ده بس. اتصل بالسيرفر عشان تشتغل مع باقي الأجهزة وتطبع على طابعة المحل.',
  'conn_server': 'السيرفر',
  'conn_account': 'الحساب',
  'conn_last_sync': 'آخر مزامنة',
  'conn_never': 'لسه',
  'conn_connect': 'اتصل بالسيرفر',
  'conn_connect_hint': 'افتح تطبيق سيرفر الشبكة > الأجهزة، وامسح كود QR من هنا.',
  'conn_qr_invalid': 'الكود ده مش كود اتصال بالسيرفر. امسح الكود اللي في تطبيق سيرفر الشبكة.',
  'conn_disconnect': 'قطع الاتصال',
  'conn_disconnect_confirm': 'هتقطع اتصال الجهاز ده بالسيرفر وتسجّل خروج. البيانات اللي لسه ما اتزامنتش هتفضل على الجهاز.',
  'conn_sync_now': 'زامن دلوقتي',
  'conn_synced': 'تمت المزامنة',
  'conn_network_moved': 'كل إعدادات الشبكة والطابعات والكاميرات وباقي الأجهزة بقت في تطبيق «سيرفر الشبكة».',
  'tables_qr_in_server': 'منيو الطاولات بيشتغل من تطبيق سيرفر الشبكة. اطبع أكواد الطاولات من هناك: الشبكة > منيو الشبكة.',
  'sh_general_sub2': 'نوع النشاط، اللغة والمظهر، العملة والضريبة والأسعار',
  'sh_section_account': 'الاشتراك والخطة',
  'sh_license_alerts_sub': 'تنبيهات تراخيص المحل والسجلات قبل ما تخلص',
  'sh_section_security': 'المستخدمين والأمان',
  'sh_users_sub2': 'الحسابات، الأدوار، والشاشات المسموحة لكل موظف',
  'sh_section_data': 'البيانات',
  'sh_export': 'التصدير والملصقات',
  'sh_export_sub': 'تصدير PDF وExcel وCSV، واستعادة نسخة، وطباعة ملصقات الباركود',
  'sh_section_connections': 'الاتصال والتكاملات',
  'sh_integrations': 'التكاملات',
  'sh_integrations_sub': 'واتساب، الفاتورة الإلكترونية، الدفع، التوصيل، وتصدير المحاسبة',
  'sh_section_app': 'التطبيق',
  'signup_business_title': 'نوع النشاط',
  'signup_business_desc': 'الشاشات والمصطلحات والوظائف الجاهزة بتتظبط على نوع نشاطك، وتقدر تغيّره بعدين من الإعدادات.',
  'signup_pick_business': 'اختار نوع النشاط الأول',
  'server_account_saas_title': 'الحساب ده خاص بتطبيق السيرفر',
  'server_account_saas_desc':
      'حساب السيرفر بيدير الشبكة والأجهزة من تطبيق «سيرفر الشبكة». سجّل الدخول هنا بحساب المدير أو الموظف.',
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
