import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../utils/arabic_pdf_text.dart';

/// خطوط PDF (Cairo من الأصول) مع بديل احتياطي لو لم تُحمّل.
class PdfFonts {
  const PdfFonts({required this.regular, required this.bold});

  final pw.Font regular;
  final pw.Font bold;
}

Future<PdfFonts> loadPdfFonts() async {
  try {
    final regularData = await rootBundle.load('assets/fonts/Cairo-Regular.ttf');
    final boldData = await rootBundle.load('assets/fonts/Cairo-Bold.ttf');
    return PdfFonts(
      regular: pw.Font.ttf(regularData),
      bold: pw.Font.ttf(boldData),
    );
  } catch (_) {
    return PdfFonts(
      regular: pw.Font.helvetica(),
      bold: pw.Font.helveticaBold(),
    );
  }
}

pw.Widget pdfText(
  String text,
  PdfFonts fonts, {
  double size = 11,
  bool bold = false,
  PdfColor? color,
  pw.TextAlign align = pw.TextAlign.right,
}) {
  return pw.Text(
    pdfVisual(text),
    textDirection: pw.TextDirection.ltr,
    textAlign: align,
    style: pw.TextStyle(
      font: bold ? fonts.bold : fonts.regular,
      fontSize: size,
      color: color,
    ),
  );
}

pw.Widget pdfHeader({
  required PdfFonts fonts,
  required String storeName,
  required String title,
  required String subtitle,
}) {
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: <pw.Widget>[
      pdfText(storeName, fonts, size: 13, bold: true),
      pw.SizedBox(height: 2),
      pdfText(title, fonts, size: 18, bold: true),
      pw.SizedBox(height: 2),
      pdfText(subtitle, fonts, size: 9, color: PdfColors.grey700),
      pw.SizedBox(height: 6),
      pw.Divider(color: PdfColors.grey500, thickness: 0.6),
    ],
  );
}

pw.Widget _pdfCell(String text, PdfFonts fonts, {bool bold = false}) {
  return pw.Padding(
    padding: const pw.EdgeInsets.all(4),
    child: pw.Align(
      alignment: pw.Alignment.centerRight,
      child: pdfText(text, fonts, size: 9, bold: bold),
    ),
  );
}

/// جدول PDF أبسط مع دعم عناوين مكررة على كل صفحة.
pw.Widget pdfTable(
  PdfFonts fonts,
  List<String> headers,
  List<List<String>> rows,
) {
  return pw.Table(
    border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
    children: <pw.TableRow>[
      pw.TableRow(
        repeat: true,
        decoration: const pw.BoxDecoration(color: PdfColors.grey200),
        children: <pw.Widget>[
          for (final header in headers) _pdfCell(header, fonts, bold: true),
        ],
      ),
      for (final row in rows)
        pw.TableRow(
          children: <pw.Widget>[
            for (var i = 0; i < headers.length; i++)
              _pdfCell(i < row.length ? row[i] : '', fonts),
          ],
        ),
    ],
  );
}

/// جدول مفتاح/قيمة (ملخص الأرقام).
pw.Widget pdfSummaryTable(
  PdfFonts fonts,
  List<MapEntry<String, String>> entries,
) {
  return pw.Table(
    border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
    children: <pw.TableRow>[
      for (final entry in entries)
        pw.TableRow(
          children: <pw.Widget>[
            _pdfCell(entry.key, fonts, bold: true),
            _pdfCell(entry.value, fonts),
          ],
        ),
    ],
  );
}
