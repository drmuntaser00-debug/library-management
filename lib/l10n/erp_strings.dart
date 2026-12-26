import 'app_strings.dart';
import 'strings_en.dart';

/// نصوص المزايا الجديدة (المطبخ، الأدوار، المشاركة، المسح، الذروة).
const Map<String, String> _erpAr = <String, String>{
  'insight_peak_hour': 'أكثر ساعة مبيعاً: {hour}:00 ({orders} فاتورة)',
  'kitchen_elapsed': '{min} د',
  'kitchen_branch': 'الفرع',
  'kitchen_all_branches': 'كل الفروع',
  'kitchen_sound_on': 'تنبيه صوتي',
  'kitchen_sound_off': 'صامت',
  'kitchen_new_order': 'طلب جديد',
  'kitchen_new_order_body': '{invoice} • {place}',
  'kitchen_items': '{count} صنف',
  'kitchen_no_prices': 'العرض بدون أسعار',
  'kitchen_auto_refresh': 'تحديث تلقائي كل {sec} ث',
  'scan_barcode': 'مسح باركود',
  'scan_barcode_hint': 'وجّه الكاميرا نحو الباركود',
  'share_receipt_pdf': 'مشاركة PDF',
  'share_failed': 'تعذر فتح قائمة المشاركة',
  'share_done': 'تم فتح قائمة المشاركة',
  'low_stock_alert_title': 'تنبيه مخزون',
  'low_stock_alert_body': '{name} بقي منه {qty} فقط',
  'notifications_mark_read': 'تم تحديد التنبيهات كمقروءة',
  'role_admin': 'مدير',
  'role_employee': 'موظف عام',
  'role_cashier': 'كاشير',
  'role_kitchen': 'مطبخ',
  'role_waiter': 'ويتر',
  'role_pharmacist': 'صيدلي',
  'role_stockkeeper': 'أمين مخزن',
  'role_receptionist': 'استقبال',
  'role_coach': 'مدرب',
  'role_accountant': 'محاسب',
  'role_doctor': 'طبيب',
  'role_lab_technician': 'فني معمل',
  'role_super_admin': 'مسؤول عام',
};

const Map<String, String> _erpEn = <String, String>{
  'insight_peak_hour': 'Peak sales hour: {hour}:00 ({orders} invoices)',
  'kitchen_elapsed': '{min}m',
  'kitchen_branch': 'Branch',
  'kitchen_all_branches': 'All branches',
  'kitchen_sound_on': 'Sound on',
  'kitchen_sound_off': 'Muted',
  'kitchen_new_order': 'New order',
  'kitchen_new_order_body': '{invoice} • {place}',
  'kitchen_items': '{count} items',
  'kitchen_no_prices': 'No prices view',
  'kitchen_auto_refresh': 'Auto refresh every {sec}s',
  'scan_barcode': 'Scan barcode',
  'scan_barcode_hint': 'Point the camera at a barcode',
  'share_receipt_pdf': 'Share PDF',
  'share_failed': 'Could not open the share sheet',
  'share_done': 'Share sheet opened',
  'low_stock_alert_title': 'Low stock',
  'low_stock_alert_body': 'Only {qty} left of {name}',
  'notifications_mark_read': 'Notifications marked as read',
  'role_admin': 'Manager',
  'role_employee': 'General staff',
  'role_cashier': 'Cashier',
  'role_kitchen': 'Kitchen',
  'role_waiter': 'Waiter',
  'role_pharmacist': 'Pharmacist',
  'role_stockkeeper': 'Stock keeper',
  'role_receptionist': 'Receptionist',
  'role_coach': 'Coach',
  'role_accountant': 'Accountant',
  'role_doctor': 'Doctor',
  'role_lab_technician': 'Lab technician',
  'role_super_admin': 'Super admin',
};

String erpText(AppStrings strings, String key) {
  final map = identical(strings, AppStringsEn) ? _erpEn : _erpAr;
  return map[key] ?? strings.t(key);
}

String erpFormat(AppStrings strings, String key, Map<String, Object> args) {
  var text = erpText(strings, key);
  args.forEach((name, value) {
    text = text.replaceAll('{$name}', '$value');
  });
  return text;
}
