import 'app_strings.dart';
import 'strings_en.dart';

/// نصوص اختصار «تسجيل الحضور» للموظف (عربي/إنجليزي).
const Map<String, String> _attendanceShortcutAr = <String, String>{
  'attendance_quick_title': 'تسجيل الحضور',
  'attendance_quick_desc': 'امسح رمز QR للحضور عند البوابة ليُسجَّل حضورك مباشرة',
  'attendance_quick_scan': 'مسح QR الحضور',
  'attendance_quick_hint': 'وجّه الكاميرا ناحية كود QR المطبوع عند البوابة أو الاستقبال.',
  'attendance_quick_status_in': 'تم تسجيل حضورك اليوم — {time}',
  'attendance_quick_status_out': 'آخر حركة اليوم انصراف — {time}',
  'attendance_quick_status_none': 'لم تسجّل حضورك اليوم بعد',
  'attendance_quick_hours': 'ساعات اليوم: {hours}',
  'attendance_quick_recent': 'حركاتك اليوم',
  'attendance_quick_in': 'حضور',
  'attendance_quick_out': 'انصراف',
};

const Map<String, String> _attendanceShortcutEn = <String, String>{
  'attendance_quick_title': 'Check in',
  'attendance_quick_desc': 'Scan the door QR to record your attendance right away',
  'attendance_quick_scan': 'Scan check-in QR',
  'attendance_quick_hint': 'Point the camera at the QR printed at the door or reception.',
  'attendance_quick_status_in': 'Checked in today — {time}',
  'attendance_quick_status_out': 'Last record today: check-out — {time}',
  'attendance_quick_status_none': 'You have not checked in today',
  'attendance_quick_hours': 'Hours today: {hours}',
  'attendance_quick_recent': 'Your records today',
  'attendance_quick_in': 'Check in',
  'attendance_quick_out': 'Check out',
};

String attendanceShortcutText(AppStrings strings, String key) {
  final map = identical(strings, AppStringsEn) ? _attendanceShortcutEn : _attendanceShortcutAr;
  return map[key] ?? strings.t(key);
}

String attendanceShortcutFormat(AppStrings strings, String key, Map<String, Object> args) {
  var text = attendanceShortcutText(strings, key);
  args.forEach((name, value) {
    text = text.replaceAll('{$name}', '$value');
  });
  return text;
}
