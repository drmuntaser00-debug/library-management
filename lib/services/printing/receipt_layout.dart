/// بناء سطور الإيصال التي تُعرض في المعاينة وتُرسل للطابعة.
enum ReceiptAlign { start, center, end }

class ReceiptLine {
  const ReceiptLine(this.text, {this.bold = false, this.align = ReceiptAlign.start, this.doubleHeight = false});
  final String text;
  final bool bold;
  final bool doubleHeight;
  final ReceiptAlign align;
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

int charsPerLineForPaperWidth(int paperWidthMm) {
  // 58mm ≈ 32 حرفاً، 80mm ≈ 42 حرفاً.
  return paperWidthMm >= 76 ? 42 : 32;
}
