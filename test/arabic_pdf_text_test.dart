import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/utils/arabic_pdf_text.dart';

void main() {
  test('shapes isolated, initial and final forms', () {
    expect(shapeArabic('ب'), '\uFE8F');
    expect(shapeArabic('بب'), '\uFE91\uFE90');
    expect(shapeArabic('لا'), '\uFEFB');
    expect(shapeArabic('بلا'), '\uFE91\uFEFC');
  });

  test('pdfVisual reverses arabic runs and keeps latin/digits intact', () {
    expect(pdfVisual('abc'), 'abc');
    expect(pdfVisual('INV-2026-001'), 'INV-2026-001');
    expect(pdfVisual('12'), '12');
    // حرفان عربيان: يُعكسان بعد التشكيل
    expect(pdfVisual('أب'), '\uFE8F\uFE83');
    // الرقم يبقى كما هو ويتحرك للمقدمة المرئية مع كلمة عربية
    expect(pdfVisual('12 ب'), '\uFE8F 12');
  });

  test('empty text stays empty', () {
    expect(pdfVisual(''), '');
    expect(shapeArabic(''), '');
  });
}
