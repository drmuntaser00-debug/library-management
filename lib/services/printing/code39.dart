/// ترميز Code 39 (ISO/IEC 16388) لرسم الباركود النصي على الإيصال.
///
/// كل حرف = 9 عناصر بالتبادل (عمود/فراغ/عمود/فراغ/عمود/فراغ/عمود/فراغ/عمود)
/// و3 منها عريضة. النص يُحصر بين نجمتين (نجمة البداية ونجمة النهاية).
class Code39Bar {
  const Code39Bar({required this.start, required this.width, required this.isBar});

  /// بداية العمود/الفراغ بوحدات القياس.
  final double start;

  /// عرض العمود/الفراغ بوحدات القياس.
  final double width;

  /// true = عمود أسود، false = فراغ أبيض.
  final bool isBar;
}

class Code39Encoding {
  const Code39Encoding({
    required this.text,
    required this.bars,
    required this.totalWidth,
  });

  /// النص المرمّز كامل بين نجمتين.
  final String text;

  /// الأعمدة السوداء فقط (الفراغات تُستنتج من المسافات بينها).
  final List<Code39Bar> bars;

  /// العرض الكلي للباركود بوحدات القياس.
  final double totalWidth;
}

/// أنماط Code 39 من ISO/IEC 16388: كل نمط 9 خانات، 1 = عنصر عريض و0 = ضيق
/// (بالتناوب: عمود، فراغ، عمود، فراغ، عمود، فراغ، عمود، فراغ، عمود).
const Map<String, String> code39Patterns = <String, String>{
  '0': '000110100',
  '1': '100100001',
  '2': '001100001',
  '3': '101100000',
  '4': '000110001',
  '5': '100110000',
  '6': '001110000',
  '7': '000100101',
  '8': '100100100',
  '9': '001100100',
  'A': '100001001',
  'B': '001001001',
  'C': '101001000',
  'D': '000011001',
  'E': '100011000',
  'F': '001011000',
  'G': '000001101',
  'H': '100001100',
  'I': '001001100',
  'J': '000011100',
  'K': '100000011',
  'L': '001000011',
  'M': '101000010',
  'N': '000010011',
  'O': '100010010',
  'P': '001010010',
  'Q': '000000111',
  'R': '100000110',
  'S': '001000110',
  'T': '000010110',
  'U': '110000001',
  'V': '011000001',
  'W': '111000000',
  'X': '010010001',
  'Y': '110010000',
  'Z': '011010000',
  '-': '010000101',
  '.': '110000100',
  ' ': '011000100',
  r'$': '010101000',
  '/': '010100010',
  '+': '010001010',
  '%': '000101010',
  '*': '010010100',
};

/// ينظّف النص للترميز: حروف كبيرة، وأي حرف غير مدعوم يتحول إلى شرطة.
String normalizeCode39Input(String input) {
  final upper = input.toUpperCase();
  final buffer = StringBuffer();
  for (final rune in upper.runes) {
    final ch = String.fromCharCode(rune);
    if (ch != '*' && code39Patterns.containsKey(ch)) {
      buffer.write(ch);
    } else {
      buffer.write('-');
    }
  }
  return buffer.toString();
}

/// النص كامل مع نجمة البداية والنهاية كما يُطبع تحت الباركود.
String encodeCode39Text(String input) => '*${normalizeCode39Input(input)}*';

/// يحوّل النص إلى أعمدة جاهزة للرسم. [narrow] عرض العنصر الضيق، [wide] العريض،
/// [gap] المسافة بين الحروف.
Code39Encoding encodeCode39(
  String input, {
  double narrow = 2,
  double wide = 5,
  double gap = 2,
}) {
  final safeNarrow = narrow > 0 ? narrow : 1.0;
  final safeWide = wide > safeNarrow ? wide : safeNarrow * 2;
  final safeGap = gap > 0 ? gap : safeNarrow;
  final text = encodeCode39Text(input);
  final bars = <Code39Bar>[];
  var x = 0.0;
  for (var c = 0; c < text.length; c++) {
    final pattern = code39Patterns[text[c]] ?? code39Patterns['-']!;
    for (var i = 0; i < 9; i++) {
      final width = pattern[i] == '1' ? safeWide : safeNarrow;
      if (i.isEven) {
        bars.add(Code39Bar(start: x, width: width, isBar: true));
      }
      x += width;
    }
    if (c < text.length - 1) x += safeGap;
  }
  return Code39Encoding(text: text, bars: bars, totalWidth: x);
}
