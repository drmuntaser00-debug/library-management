import 'package:intl/intl.dart';

/// تنسيقات العرض الموحدة للأرقام والتواريخ في التطبيق.
class Formatters {
  Formatters._();

  static final NumberFormat _currency = NumberFormat.currency(
    locale: 'ar',
    symbol: ' جنيه',
    decimalDigits: 2,
  );

  static final NumberFormat _number = NumberFormat.decimalPattern('ar');

  static const List<String> arabicMonths = <String>[
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  static String money(num amount) => _currency.format(amount).trim();

  static String number(num value) => _number.format(value);

  static String date(DateTime? date) =>
      date == null ? 'غير محدد' : DateFormat('yyyy-MM-dd').format(date);

  static String dateTime(DateTime? date) =>
      date == null ? 'غير محدد' : DateFormat('yyyy-MM-dd HH:mm').format(date);

  static String monthLabel(int month) => arabicMonths[(month - 1).clamp(0, 11)];

  /// عدد الأيام المتبقية حتى تاريخ الانتهاء (سلبي إذا انتهى).
  static int daysLeft(DateTime? endDate) {
    if (endDate == null) return 0;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final end = DateTime(endDate.year, endDate.month, endDate.day);
    return end.difference(today).inDays;
  }
}
