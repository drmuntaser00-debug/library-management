import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../l10n/app_strings.dart';
import '../../l10n/lan_strings.dart';
import '../lan/wifi_qr.dart';
import 'pdf_document_helpers.dart';

/// عنصر واحد في ورقة أكواد QR (طاولة + رابط المنيو).
class TableQrEntry {
  const TableQrEntry({required this.title, required this.url});

  final String title;
  final String url;
}

/// ورقة PDF فيها QR لكل طاولة (يطبعها صاحب المكان ويحطها على الطاولات).
///
/// لو اتحددت شبكة واي فاي ([wifiSsid]) يتضاف فوقهم كود QR للاتصال بالشبكة.
Future<Uint8List> buildTableQrSheetPdf({
  required AppStrings strings,
  required String storeName,
  required List<TableQrEntry> entries,
  String wifiSsid = '',
  String wifiPassword = '',
}) async {
  final fonts = await loadPdfFonts();
  final doc = pw.Document();
  final e = (String key) => lanText(strings, key);
  final wifiPayload = WifiQr.payload(ssid: wifiSsid, password: wifiPassword);

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
      margin: const pw.EdgeInsets.all(24),
      build: (context) => <pw.Widget>[
        pdfHeader(
          fonts: fonts,
          storeName: storeName,
          title: e('lan_print_qr_title'),
          subtitle: e('lan_print_qr_desc'),
        ),
        pw.SizedBox(height: 12),
        if (wifiPayload.isNotEmpty) ...<pw.Widget>[
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey500, width: 0.6),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: <pw.Widget>[
                pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  data: wifiPayload,
                  width: 110,
                  height: 110,
                ),
                pw.SizedBox(width: 14),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: <pw.Widget>[
                      pdfText(e('lan_wifi_qr_title'), fonts, size: 14, bold: true),
                      pw.SizedBox(height: 4),
                      pdfText(e('lan_wifi_qr_desc'), fonts, size: 9, color: PdfColors.grey700),
                      pw.SizedBox(height: 6),
                      pdfText(
                        '${e('lan_wifi_ssid_label')}: ${wifiSsid.trim()}',
                        fonts,
                        size: 11,
                        bold: true,
                      ),
                      pw.SizedBox(height: 2),
                      pdfText(
                        WifiQr.isOpen(wifiPassword)
                            ? e('lan_wifi_open')
                            : '${e('lan_wifi_password_label')}: $wifiPassword',
                        fonts,
                        size: 10,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 12),
        ],
        if (entries.isEmpty)
          pdfText(e('lan_no_tables'), fonts, size: 11)
        else
          pw.Wrap(
            spacing: 16,
            runSpacing: 16,
            children: <pw.Widget>[
              for (final entry in entries)
                pw.Container(
                  width: 240,
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey500, width: 0.6),
                    borderRadius: pw.BorderRadius.circular(8),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: <pw.Widget>[
                      pdfText(entry.title, fonts, size: 13, bold: true, align: pw.TextAlign.center),
                      pw.SizedBox(height: 6),
                      pw.BarcodeWidget(
                        barcode: pw.Barcode.qrCode(),
                        data: entry.url,
                        width: 110,
                        height: 110,
                      ),
                      pw.SizedBox(height: 6),
                      pdfText(e('lan_table_menu'), fonts, size: 9, color: PdfColors.grey700, align: pw.TextAlign.center),
                    ],
                  ),
                ),
            ],
          ),
      ],
    ),
  );
  return doc.save();
}
