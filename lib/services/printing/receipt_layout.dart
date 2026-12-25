/// بناء سطور الإيصال التي تُعرض في المعاينة وتُرسل للطابعة.
enum ReceiptAlign { start, center, end }

class ReceiptLine {
  const ReceiptLine(
    this.text, {
    this.bold = false,
    this.align = ReceiptAlign.start,
    this.doubleHeight = false,
    this.barcode = false,
  });
  final String text;
  final bool bold;
  final bool doubleHeight;
  final ReceiptAlign align;

  /// سطر باركود Code 39 يُطبع كباركود أصلي على الطابعة الحرارية (GS k).
  final bool barcode;

  /// تحويل السطر لـ JSON عشان يتبعت لسيرفر الشبكة يطبعه على طابعته.
  Map<String, Object> toJson() => <String, Object>{
        't': text,
        if (bold) 'b': true,
        if (doubleHeight) 'h': true,
        if (barcode) 'c': true,
        if (align != ReceiptAlign.start) 'a': align.name,
      };

  static ReceiptLine? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final text = raw['t'];
    if (text is! String) return null;
    var align = ReceiptAlign.start;
    for (final value in ReceiptAlign.values) {
      if (value.name == raw['a']) align = value;
    }
    return ReceiptLine(
      text.length > 400 ? text.substring(0, 400) : text,
      bold: raw['b'] == true,
      doubleHeight: raw['h'] == true,
      barcode: raw['c'] == true,
      align: align,
    );
  }
}

/// يقسّم نصاً طويلاً على عرض الأحرف المتاح للورق الحرارى (32 لـ 58mm، 42 لـ 80mm).
List<String> wrapText(String text, int width) {
  final safeWidth = width <= 0 ? 32 : width;
  final result = <String>[];
  for (final rawLine in text.split('\n')) {
    if (rawLine.length <= safeWidth) {
      result.add(rawLine);
      continue;
    }
    var start = 0;
    while (start < rawLine.length) {
      final end = (start + safeWidth) > rawLine.length ? rawLine.length : start + safeWidth;
      result.add(rawLine.substring(start, end));
      start = end;
    }
  }
  return result;
}

/// سطر بعمودين (وصف على اليسار وقيمة على اليمين) بمسافات ثابتة.
String twoColumnLine(String left, String right, int width) {
  final safeWidth = width <= 0 ? 32 : width;
  final space = safeWidth - left.length - right.length;
  if (space < 1) return '$left $right';
  return '$left${' ' * space}$right';
}

/// سطر فاصل بعرض الورق بالكامل.
String separatorLine(int width, {String char = '-'}) {
  final safeWidth = width <= 0 ? 32 : width;
  return List<String>.filled(safeWidth, char).join();
}

/// نص في منتصف سطر بعرض [width] (للاستخدام في النص العادي/الحراري النصي).
String centerLine(String text, int width) {
  final safeWidth = width <= 0 ? 32 : width;
  final trimmed = text.length > safeWidth ? text.substring(0, safeWidth) : text;
  final pad = safeWidth - trimmed.length;
  if (pad <= 0) return trimmed;
  final left = pad ~/ 2;
  return '${' ' * left}$trimmed${' ' * (pad - left)}';
}

int charsPerLineForPaperWidth(int paperWidthMm) {
  // 58mm ≈ 32 حرفاً، 80mm ≈ 42 حرفاً.
  return paperWidthMm >= 76 ? 42 : 32;
}
