import 'dart:math' as math;

import '../analytics/money_math.dart';

/// حسابات الدفع النقدي في نقطة البيع: أقتراح فئات سريعة، الفكة، ولوحة الأرقام.

/// يقترح فئات نقدية سريعة للدفع: المبلغ بالضبط أولاً (لو أكبر من صفر) ثم أقرب
/// فئة أكبر من فئات 5/10/50/100/200/500/1000 مرتبة تصاعدياً بلا تكرار.
List<double> suggestCashAmounts(double total, {int maxOptions = 4}) {
  final safe = total.isFinite && total > 0 ? round2(total) : 0.0;
  final options = <double>[];
  void addOption(double value) {
    final rounded = round2(value);
    if (rounded <= 0) return;
    if (safe > 0 && rounded < safe) return;
    if (!options.contains(rounded)) options.add(rounded);
  }

  if (safe > 0) addOption(safe);
  if (safe > 0) {
    for (final step in const <double>[5, 10, 50, 100, 200, 500, 1000]) {
      final next = (safe / step).ceil() * step;
      if (next > safe) addOption(next);
    }
  }
  options.sort();
  if (safe > 0 && options.remove(safe)) {
    options.insert(0, safe);
  }
  if (options.length > maxOptions) return options.sublist(0, maxOptions);
  return options;
}

/// الفكة المستحقة للعميل (لا تقل عن صفر).
double cashChange({required double total, required double tendered}) {
  final safeTotal = total.isFinite && total > 0 ? total : 0.0;
  final safeTendered = tendered.isFinite && tendered > 0 ? tendered : 0.0;
  return round2(math.max(0.0, safeTendered - safeTotal));
}

/// هل المبلغ المدفوع نقداً يكفي الإجمالي؟
bool cashCoversTotal({required double total, required double tendered}) {
  final safeTotal = total.isFinite && total > 0 ? total : 0.0;
  final safeTendered = tendered.isFinite && tendered > 0 ? tendered : 0.0;
  return safeTendered + 0.000001 >= safeTotal;
}

/// يضيف ضغطة من لوحة الأرقام على مخزن المبلغ: أرقام وفاصلة عشرية واحدة
/// وبحد أقصى خانتين عشريتين وتسع خانات صحيحة.
String appendCashDigit(String buffer, String key) {
  if (key.isEmpty) return buffer;
  if (key == '.') {
    if (buffer.contains('.')) return buffer;
    if (buffer.isEmpty) return '0.';
    return '$buffer.';
  }
  var digits = 0;
  for (final ch in key.split('')) {
    if (ch.codeUnitAt(0) < 48 || ch.codeUnitAt(0) > 57) return buffer;
    digits++;
  }
  if (digits == 0) return buffer;
  final dotIndex = buffer.indexOf('.');
  final intDigits = dotIndex < 0 ? buffer.length : dotIndex;
  if (dotIndex < 0 && intDigits >= 7) return buffer;
  if (dotIndex >= 0 && buffer.length - dotIndex - 1 >= 2) return buffer;
  return '$buffer$key';
}

/// يمسح آخر خانة من مخزن المبلغ.
String removeCashDigit(String buffer) {
  if (buffer.isEmpty) return '';
  return buffer.substring(0, buffer.length - 1);
}

/// يحوّل مخزن المبلغ إلى رقم (صفر لو فارغ أو غير صالح).
double parseCashBuffer(String buffer) {
  final parsed = double.tryParse(buffer.trim());
  if (parsed == null || !parsed.isFinite || parsed < 0) return 0;
  return round2(parsed);
}
