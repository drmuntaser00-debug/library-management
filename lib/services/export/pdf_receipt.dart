import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../l10n/app_strings.dart';
import '../../models/models.dart';
import '../../utils/formatters.dart';
import '../printing/receipt_layout.dart';
import 'pdf_document_helpers.dart';

PdfPageFormat _rollFormat(int paperWidthMm) =>
    paperWidthMm >= 76 ? PdfPageFormat.roll80 : PdfPageFormat.roll57;

/// إيصال بيع PDF (يُطبع من حوار الطباعة في النظام أو يُحفظ كملف).
Future<Uint8List> buildReceiptPdf({
  required AppStrings strings,
  required String storeName,
  required Sale sale,
  required List<SaleItem> items,
  int paperWidthMm = 80,
}) async {
  final fonts = await loadPdfFonts();
  final doc = pw.Document();
  final s = strings.t;

  doc.addPage(
    pw.Page(
      pageFormat: _rollFormat(paperWidthMm),
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
      margin: const pw.EdgeInsets.all(10),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: <pw.Widget>[
          pdfText(storeName, fonts, size: 14, bold: true, align: pw.TextAlign.center),
          pdfText(sale.invoiceNumber, fonts, size: 10, align: pw.TextAlign.center),
          pdfText(Formatters.dateTime(sale.saleDate), fonts, size: 9, align: pw.TextAlign.center),
          pw.Divider(color: PdfColors.grey500, thickness: 0.5),
          if ((sale.customerName ?? '').isNotEmpty)
            pdfText(sale.customerName!, fonts, size: 10),
          for (final item in items)
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 1),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: <pw.Widget>[
                  pw.Expanded(
                    child: pdfText(
                      '${item.productName} × ${item.quantity.toStringAsFixed(1)}',
                      fonts,
                      size: 9,
                    ),
                  ),
                  pdfText(Formatters.money(item.total), fonts, size: 9),
                ],
              ),
            ),
          pw.Divider(color: PdfColors.grey500, thickness: 0.5),
          _receiptRow(fonts, s('pos_subtotal'), Formatters.money(sale.subtotal)),
          if (sale.discount > 0)
            _receiptRow(fonts, s('pos_discount'), '- ${Formatters.money(sale.discount)}'),
          if (sale.taxAmount > 0)
            _receiptRow(fonts, s('pos_tax'), Formatters.money(sale.taxAmount)),
          _receiptRow(fonts, s('grand_total'), Formatters.money(sale.totalAmount), bold: true),
          _receiptRow(fonts, s('pos_paid'), Formatters.money(sale.paidAmount)),
          if (sale.remainingAmount > 0)
            _receiptRow(fonts, s('pos_remaining'), Formatters.money(sale.remainingAmount), bold: true),
          pw.SizedBox(height: 6),
          pdfText('QR:${sale.invoiceNumber}', fonts, size: 8, align: pw.TextAlign.center),
        ],
      ),
    ),
  );
  return doc.save();
}

pw.Widget _receiptRow(PdfFonts fonts, String label, String value, {bool bold = false}) {
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 1),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: <pw.Widget>[
        pdfText(label, fonts, size: bold ? 11 : 9, bold: bold),
        pdfText(value, fonts, size: bold ? 11 : 9, bold: bold),
      ],
    ),
  );
}

/// إيصال PDF من سطور جاهزة (يطبعه نظام التشغيل عبر `printing`).
Future<Uint8List> buildReceiptLinesPdf({
  required List<ReceiptLine> lines,
  int paperWidthMm = 80,
}) async {
  final fonts = await loadPdfFonts();
  final doc = pw.Document();
  doc.addPage(
    pw.Page(
      pageFormat: _rollFormat(paperWidthMm),
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
      margin: const pw.EdgeInsets.all(8),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: <pw.Widget>[
          for (final line in lines)
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 0.8),
              child: pdfText(
                line.text,
                fonts,
                size: line.doubleHeight ? 12 : 9,
                bold: line.bold,
                align: line.align == ReceiptAlign.center
                    ? pw.TextAlign.center
                    : (line.align == ReceiptAlign.end ? pw.TextAlign.right : pw.TextAlign.left),
              ),
            ),
        ],
      ),
    ),
  );
  return doc.save();
}

/// ملصق QR PDF (لطباعة شبكة/USB/طابعة النظام).
Future<Uint8List> buildQrLabelPdf({
  required String title,
  required String subtitle,
  required String qrData,
}) async {
  final fonts = await loadPdfFonts();
  final doc = pw.Document();
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.roll80,
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
      margin: const pw.EdgeInsets.all(10),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: <pw.Widget>[
          pdfText(title, fonts, size: 13, bold: true, align: pw.TextAlign.center),
          pdfText(subtitle, fonts, size: 10, align: pw.TextAlign.center),
          pw.SizedBox(height: 8),
          pw.Center(
            child: pw.BarcodeWidget(
              barcode: pw.Barcode.qrCode(),
              data: qrData,
              width: 120,
              height: 120,
            ),
          ),
          pw.SizedBox(height: 8),
          pdfText(qrData, fonts, size: 8, align: pw.TextAlign.center),
        ],
      ),
    ),
  );
  return doc.save();
}
