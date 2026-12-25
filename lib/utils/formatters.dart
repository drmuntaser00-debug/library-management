import 'package:intl/intl.dart';

import '../l10n/current_locale.dart';

/// تنسيقات العرض الموحدة للأرقام والتواريخ في التطبيق.
class Formatters {
  Formatters._();

  static final NumberFormat _currency = NumberFormat.currency(
    locale: 'ar',
    symbol: ' جنيه',
    decimalDigits: 2,
  );

  static final NumberFormat _currencyEn = NumberFormat.currency(
    locale: 'en',
    symbol: 'EGP ',
    decimalDigits: 2,
  );

  static final NumberFormat _number = NumberFormat.decimalPattern('ar');
  static final NumberFormat _numberEn = NumberFormat.decimalPattern('en');

  static const List<String> englishMonths = <String>[
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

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

  static String money(num amount) => (CurrentStrings.isEnglish ? _currencyEn : _currency).format(amount).trim();

  static String number(num value) => (CurrentStrings.isEnglish ? _numberEn : _number).format(value);

  static String get _notSet => CurrentStrings.isEnglish ? 'Not set' : 'غير محدد';

  static String date(DateTime? date) =>
      date == null ? _notSet : DateFormat('yyyy-MM-dd').format(date);

  static String dateTime(DateTime? date) =>
      date == null ? _notSet : DateFormat('yyyy-MM-dd HH:mm').format(date);

  static String monthLabel(int month) =>
      (CurrentStrings.isEnglish ? englishMonths : arabicMonths)[(month - 1).clamp(0, 11)];

  /// عدد الأيام المتبقية حتى تاريخ الانتهاء (سلبي إذا انتهى).
  static int daysLeft(DateTime? endDate) {
    if (endDate == null) return 0;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final end = DateTime(endDate.year, endDate.month, endDate.day);
    return end.difference(today).inDays;
  }
}
