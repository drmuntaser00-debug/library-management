/// تحويل النص العربي إلى صورته المرئية لعرضه في PDF.
///
/// حزمة `pdf` لا تُطبّق تشكيل الحروف العربية (أشكالها المتصلة/المنفصلة)
/// ولا اتجاه الكتابة من اليمين لليسار، لذلك نُحوّل كل حرف إلى شكله الصحيح
/// (Arabic Presentation Forms-B) ثم نعيد ترتيب المقاطع إلى الترتيب المرئي،
/// ونطبع الناتج باتجاه LTR.
library;

/// الأشكال الأربعة لكل حرف: [منفصل، نهائي، ابتدائي، وسطي]، و0 تعني غير موجود.
const Map<int, List<int>> _arabicForms = <int, List<int>>{
  0x0621: <int>[0xFE80, 0, 0, 0], // ء
  0x0622: <int>[0xFE81, 0xFE82, 0, 0], // آ
  0x0623: <int>[0xFE83, 0xFE84, 0, 0], // أ
  0x0624: <int>[0xFE85, 0xFE86, 0, 0], // ؤ
  0x0625: <int>[0xFE87, 0xFE88, 0, 0], // إ
  0x0626: <int>[0xFE89, 0xFE8A, 0xFE8B, 0xFE8C], // ئ
  0x0627: <int>[0xFE8D, 0xFE8E, 0, 0], // ا
  0x0628: <int>[0xFE8F, 0xFE90, 0xFE91, 0xFE92], // ب
  0x0629: <int>[0xFE93, 0xFE94, 0, 0], // ة
  0x062A: <int>[0xFE95, 0xFE96, 0xFE97, 0xFE98], // ت
  0x062B: <int>[0xFE99, 0xFE9A, 0xFE9B, 0xFE9C], // ث
  0x062C: <int>[0xFE9D, 0xFE9E, 0xFE9F, 0xFEA0], // ج
  0x062D: <int>[0xFEA1, 0xFEA2, 0xFEA3, 0xFEA4], // ح
  0x062E: <int>[0xFEA5, 0xFEA6, 0xFEA7, 0xFEA8], // خ
  0x062F: <int>[0xFEA9, 0xFEAA, 0, 0], // د
  0x0630: <int>[0xFEAB, 0xFEAC, 0, 0], // ذ
  0x0631: <int>[0xFEAD, 0xFEAE, 0, 0], // ر
  0x0632: <int>[0xFEAF, 0xFEB0, 0, 0], // ز
  0x0633: <int>[0xFEB1, 0xFEB2, 0xFEB3, 0xFEB4], // س
  0x0634: <int>[0xFEB5, 0xFEB6, 0xFEB7, 0xFEB8], // ش
  0x0635: <int>[0xFEB9, 0xFEBA, 0xFEBB, 0xFEBC], // ص
  0x0636: <int>[0xFEBD, 0xFEBE, 0xFEBF, 0xFEC0], // ض
  0x0637: <int>[0xFEC1, 0xFEC2, 0xFEC3, 0xFEC4], // ط
  0x0638: <int>[0xFEC5, 0xFEC6, 0xFEC7, 0xFEC8], // ظ
  0x0639: <int>[0xFEC9, 0xFECA, 0xFECB, 0xFECC], // ع
  0x063A: <int>[0xFECD, 0xFECE, 0xFECF, 0xFED0], // غ
  0x0641: <int>[0xFED1, 0xFED2, 0xFED3, 0xFED4], // ف
  0x0642: <int>[0xFED5, 0xFED6, 0xFED7, 0xFED8], // ق
  0x0643: <int>[0xFED9, 0xFEDA, 0xFEDB, 0xFEDC], // ك
  0x0644: <int>[0xFEDD, 0xFEDE, 0xFEDF, 0xFEE0], // ل
  0x0645: <int>[0xFEE1, 0xFEE2, 0xFEE3, 0xFEE4], // م
  0x0646: <int>[0xFEE5, 0xFEE6, 0xFEE7, 0xFEE8], // ن
  0x0647: <int>[0xFEE9, 0xFEEA, 0xFEEB, 0xFEEC], // ه
  0x0648: <int>[0xFEED, 0xFEEE, 0, 0], // و
  0x0649: <int>[0xFEEF, 0xFEF0, 0, 0], // ى
  0x064A: <int>[0xFEF1, 0xFEF2, 0xFEF3, 0xFEF4], // ي
};

/// روابط لام + ألف: [منفصل، نهائي].
const Map<int, List<int>> _lamAlefLigatures = <int, List<int>>{
  0x0622: <int>[0xFEF5, 0xFEF6], // لآ
  0x0623: <int>[0xFEF7, 0xFEF8], // لأ
  0x0625: <int>[0xFEF9, 0xFEFA], // لإ
  0x0627: <int>[0xFEFB, 0xFEFC], // لا
};

bool _connectsForward(int rune) {
  final forms = _arabicForms[rune];
  return forms != null && forms[2] != 0;
}

bool _connectsBackward(int rune) {
  final forms = _arabicForms[rune];
  return forms != null && forms[1] != 0;
}

/// يُشكّل الحروف العربية في سلسلة (بدون عكس الترتيب).
String shapeArabic(String input) {
  final runes = input.runes.toList();
  final out = <int>[];
  var i = 0;
  while (i < runes.length) {
    final r = runes[i];
    if (!_arabicForms.containsKey(r)) {
      out.add(r);
      i++;
      continue;
    }
    if (r == 0x0644 && i + 1 < runes.length) {
      final ligature = _lamAlefLigatures[runes[i + 1]];
      if (ligature != null) {
        final joinsPrev = i > 0 && _connectsForward(runes[i - 1]);
        out.add(joinsPrev ? ligature[1] : ligature[0]);
        i += 2;
        continue;
      }
    }
    final prev = i > 0 ? runes[i - 1] : 0;
    final next = i + 1 < runes.length ? runes[i + 1] : 0;
    final joinsPrev = _connectsForward(prev);
    final joinsNext = _connectsBackward(next);
    final forms = _arabicForms[r]!;
    int chosen;
    if (joinsPrev && joinsNext && forms[3] != 0) {
      chosen = forms[3];
    } else if (joinsPrev && forms[1] != 0) {
      chosen = forms[1];
    } else if (joinsNext && forms[2] != 0) {
      chosen = forms[2];
    } else {
      chosen = forms[0];
    }
    out.add(chosen);
    i++;
  }
  return String.fromCharCodes(out);
}

bool _isArabicLetter(int rune) => _arabicForms.containsKey(rune);

bool _isDiacritic(int rune) =>
    (rune >= 0x064B && rune <= 0x0652) || rune == 0x0670 || rune == 0x0640;

bool _isLatinOrDigit(int rune) {
  if (rune >= 0x30 && rune <= 0x39) return true; // 0-9
  if (rune >= 0x41 && rune <= 0x5A) return true; // A-Z
  if (rune >= 0x61 && rune <= 0x7A) return true; // a-z
  if (rune >= 0x0660 && rune <= 0x0669) return true; // ٠-٩
  if (rune >= 0x06F0 && rune <= 0x06F9) return true; // ۰-۹
  const separators = <int>[0x2E, 0x2C, 0x25, 0x2D, 0x2B, 0x2F, 0x3A, 0x5F];
  return separators.contains(rune);
}

class _Token {
  _Token(this.isArabic, this.text);
  final bool isArabic;
  final String text;
}

List<_Token> _tokenize(String input) {
  final runes = input.runes.toList();
  final tokens = <_Token>[];
  var i = 0;
  while (i < runes.length) {
    final r = runes[i];
    if (_isArabicLetter(r) || _isDiacritic(r)) {
      final buffer = <int>[];
      while (i < runes.length && (_isArabicLetter(runes[i]) || _isDiacritic(runes[i]))) {
        buffer.add(runes[i]);
        i++;
      }
      tokens.add(_Token(true, String.fromCharCodes(buffer)));
    } else if (_isLatinOrDigit(r)) {
      final buffer = <int>[];
      while (i < runes.length && _isLatinOrDigit(runes[i])) {
        buffer.add(runes[i]);
        i++;
      }
      tokens.add(_Token(false, String.fromCharCodes(buffer)));
    } else {
      tokens.add(_Token(false, String.fromCharCodes(<int>[r])));
      i++;
    }
  }
  return tokens;
}

/// يحوّل سطراً منطقياً إلى نص جاهز للرسم في PDF باتجاه LTR.
String pdfVisual(String text) {
  if (text.isEmpty) return text;
  final tokens = _tokenize(text);
  final buffer = StringBuffer();
  for (final token in tokens.reversed) {
    if (token.isArabic) {
      final shaped = shapeArabic(token.text);
      buffer.write(String.fromCharCodes(shaped.runes.toList().reversed));
    } else {
      buffer.write(token.text);
    }
  }
  return buffer.toString();
}
