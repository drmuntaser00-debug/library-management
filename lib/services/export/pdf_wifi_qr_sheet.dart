import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../l10n/app_strings.dart';
import '../../l10n/lan_strings.dart';
import '../lan/wifi_qr.dart';
import 'pdf_document_helpers.dart';

/// ورقة PDF فيها كود QR كبير للاتصال بواي فاي المحل (الزبون يصوره ويدخل على الشبكة).
Future<Uint8List> buildWifiQrSheetPdf({
  required AppStrings strings,
  required String storeName,
  required String ssid,
  String password = '',
}) async {
  final fonts = await loadPdfFonts();
  final doc = pw.Document();
  final e = (String key) => lanText(strings, key);
  final payload = WifiQr.payload(ssid: ssid, password: password);
  final safePayload = payload.isEmpty ? 'WIFI:T:nopass;S:;' : payload;
  final isOpen = WifiQr.isOpen(password);

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
      margin: const pw.EdgeInsets.all(32),
      build: (context) => pw.Center(
        child: pw.Column(
          mainAxisAlignment: pw.MainAxisAlignment.center,
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: <pw.Widget>[
            pdfText(storeName, fonts, size: 14, bold: true, align: pw.TextAlign.center),
            pw.SizedBox(height: 8),
            pdfText(e('lan_wifi_qr_title'), fonts, size: 22, bold: true, align: pw.TextAlign.center),
            pw.SizedBox(height: 6),
            pdfText(e('lan_wifi_qr_desc'), fonts, size: 11, color: PdfColors.grey700, align: pw.TextAlign.center),
            pw.SizedBox(height: 20),
            pw.Container(
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey600, width: 0.8),
                borderRadius: pw.BorderRadius.circular(12),
              ),
              child: pw.BarcodeWidget(
                barcode: pw.Barcode.qrCode(),
                data: safePayload,
                width: 280,
                height: 280,
              ),
            ),
            pw.SizedBox(height: 18),
            pdfText('${e('lan_wifi_ssid_label')}: ${ssid.trim()}', fonts, size: 15, bold: true, align: pw.TextAlign.center),
            pw.SizedBox(height: 6),
            pdfText(
              isOpen ? e('lan_wifi_open') : '${e('lan_wifi_password_label')}: $password',
              fonts,
              size: 13,
              align: pw.TextAlign.center,
            ),
          ],
        ),
      ),
    ),
  );
  return doc.save();
}
