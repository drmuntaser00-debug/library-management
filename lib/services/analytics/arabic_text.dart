/// تطبيع النصوص العربية للبحث: توحيد الهمزات والألف والتاء المربوطة والياء
/// وحذف التشكيل والتطويل وتوحيد الأرقام العربية والهندية.
String normalizeArabic(String input) {
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    final ch = String.fromCharCode(rune);
    if (_diacritics.contains(ch) || ch == '\u0640') continue;
    buffer.write(_mapChar(ch));
  }
  return buffer.toString().trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
}

const Set<String> _diacritics = <String>{
  '\u064B', '\u064C', '\u064D', '\u064E', '\u064F', '\u0650', '\u0651', '\u0652',
  '\u0653', '\u0654', '\u0670',
};

String _mapChar(String ch) {
  switch (ch) {
    case 'أ':
    case 'إ':
    case 'آ':
    case 'ٱ':
      return 'ا';
    case 'ى':
      return 'ي';
    case 'ة':
      return 'ه';
    case 'ؤ':
      return 'و';
    case 'ئ':
      return 'ي';
    default:
      break;
  }
  final code = ch.codeUnitAt(0);
  if (code >= 0x0660 && code <= 0x0669) {
    return String.fromCharCode(0x30 + (code - 0x0660));
  }
  if (code >= 0x06F0 && code <= 0x06F9) {
    return String.fromCharCode(0x30 + (code - 0x06F0));
  }
  return ch;
}
