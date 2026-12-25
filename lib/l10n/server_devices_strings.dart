import 'app_strings.dart';
import 'strings_en.dart';

/// نصوص تبويب «الأجهزة» في تطبيق سيرفر الشبكة.
const Map<String, String> _ar = <String, String>{
  'dev_tab': 'الأجهزة',
  'dev_printer_title': 'طابعة الإيصالات',
  'dev_printer_desc': 'أي جهاز موظف متصل بالسيرفر بيطبع إيصالاته على الطابعة دي.',
  'dev_price_tag': 'ملصق سعر',
  'dev_product': 'الصنف',
  'dev_copies': 'عدد النسخ',
  'dev_no_products': 'مفيش أصناف لطباعة ملصقاتها',
  'dev_sent': 'اتبعتت الملصقات للطابعة',
  'dev_failed': 'ما اتطبعش:',
  'dev_drawer': 'فتح درج النقود',
  'dev_drawer_sent': 'اتبعت أمر فتح الدرج',
  'dev_sound': 'تجربة الصوت',
  'dev_sound_sample': 'تجربة إعلان رقم الطلب',
  'dev_screens_title': 'الشاشات والكاميرات',
  'dev_customer_display': 'شاشة الزبون',
  'dev_customer_display_desc': 'شاشة أو تابلت قدام الزبون بيفتح عليها صفحة من السيرفر.',
  'dev_cameras': 'الكاميرات',
  'dev_cameras_desc': 'كاميرات IP بعنوان RTSP، وصور مباشرة منها.',
  'dev_camera_ai': 'تحليل الكاميرات',
  'dev_camera_ai_desc': 'مزوّد الذكاء الاصطناعي اللي بيحلل صور الكاميرات.',
  'dev_discovery_title': 'اكتشاف الأجهزة على الشبكة',
  'dev_discovery_desc': 'بث محلي بيعرّف موبايلات الموظفين والطابعات على السيرفر من غير كتابة IP.',
  'dev_discovery_failed': 'ما قدرتش أبدأ البث المحلي. اتأكد من صلاحية الشبكة المحلية.',
  'dev_ip': 'عنوان الجهاز',
  'dev_discovery_on': 'البث شغال، أجهزة اتلقت:',
  'dev_discovery_off': 'البث متوقف',
  'dev_discovery_start': 'بدء البث',
  'dev_discovery_stop': 'إيقاف البث',
  'dev_scale_title': 'الميزان ومنتجات الوزن',
  'dev_scale_desc':
      'الأصناف بالكيلو أو الجرام أو اللتر بتتباع بالوزن: الكاشير يكتب الوزن أو يقرا باركود الميزان (PLU + الوزن). أي ميزان بيطبع باركود وزن بيشتغل.',
};

const Map<String, String> _en = <String, String>{
  'dev_tab': 'Devices',
  'dev_printer_title': 'Receipt printer',
  'dev_printer_desc': 'Every staff device connected to the server prints its receipts on this printer.',
  'dev_price_tag': 'Price tag',
  'dev_product': 'Item',
  'dev_copies': 'Copies',
  'dev_no_products': 'No items to print tags for',
  'dev_sent': 'Tags sent to the printer',
  'dev_failed': 'Not printed:',
  'dev_drawer': 'Open cash drawer',
  'dev_drawer_sent': 'Drawer open command sent',
  'dev_sound': 'Test sound',
  'dev_sound_sample': 'Order number announcement test',
  'dev_screens_title': 'Screens and cameras',
  'dev_customer_display': 'Customer display',
  'dev_customer_display_desc': 'A screen or tablet facing the customer opens a page from the server.',
  'dev_cameras': 'Cameras',
  'dev_cameras_desc': 'IP cameras with an RTSP address, with live snapshots.',
  'dev_camera_ai': 'Camera analysis',
  'dev_camera_ai_desc': 'The AI provider that analyses camera snapshots.',
  'dev_discovery_title': 'Find devices on the network',
  'dev_discovery_desc': 'A local broadcast lets staff phones and printers find the server without typing an IP.',
  'dev_discovery_failed': "Couldn't start the local broadcast. Check the local network permission.",
  'dev_ip': 'Device address',
  'dev_discovery_on': 'Broadcast on, devices found:',
  'dev_discovery_off': 'Broadcast off',
  'dev_discovery_start': 'Start broadcast',
  'dev_discovery_stop': 'Stop broadcast',
  'dev_scale_title': 'Scale and weighed items',
  'dev_scale_desc':
      'Items sold by kg, gram or litre are sold by weight: the cashier types the weight or scans the scale barcode (PLU + weight). Any scale that prints weight barcodes works.',
};

String devicesText(AppStrings strings, String key) {
  final map = identical(strings, AppStringsEn) ? _en : _ar;
  return map[key] ?? strings.t(key);
}
