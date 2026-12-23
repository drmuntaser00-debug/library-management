import 'app_strings.dart';
import 'strings_en.dart';

/// نصوص طابعات البلوتوث (SPP على أندرويد / BLE على آيفون).
///
/// محفوظة هنا في ملف صغير بدل تعديل القاموسين الكبيرين strings_ar.dart
/// و strings_en.dart، وبتتقدّم على القاموس الأساسي لو نفس المفتاح موجود فيه.
const Map<String, String> _bleAr = <String, String>{
  'printer_bluetooth_unsupported': 'البلوتوث مش متاح على الجهاز ده',
  'printer_bluetooth_off': 'شغّل البلوتوث من إعدادات الجهاز وحاول تاني',
  'printer_bluetooth_permission':
      'محتاج تسمح للتطبيق باستخدام البلوتوث من إعدادات الجهاز',
  'printer_bluetooth_busy': 'الطابعة مشغولة، استنى ثانية وحاول تاني',
  'printer_ble_hint':
      'على الآيفون بندوّر على طابعات البلوتوث الحديثة BLE (طابعات ESC/POS زي Xprinter و Goojprt). الطابعات الكلاسيكية اللي بتشتغل على أندرويد مش هتظهر.',
};

const Map<String, String> _bleEn = <String, String>{
  'printer_bluetooth_unsupported': 'Bluetooth is not available on this device',
  'printer_bluetooth_off': 'Turn Bluetooth on from device settings and try again',
  'printer_bluetooth_permission':
      'Allow the app to use Bluetooth from the device settings',
  'printer_bluetooth_busy': 'The printer is busy, wait a moment and try again',
  'printer_ble_hint':
      'On iPhone the app looks for modern BLE thermal printers (ESC/POS models such as Xprinter or Goojprt). Classic Bluetooth printers will not show up.',
};

/// يرجع النص المناسب للغة الحالية؛ لو المفتاح مش موجود هنا يرجع لقاموس التطبيق.
String printerBleText(AppStrings strings, String key) {
  final map = identical(strings, AppStringsEn) ? _bleEn : _bleAr;
  return map[key] ?? strings.t(key);
}
