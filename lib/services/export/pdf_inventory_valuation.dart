import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../l10n/app_strings.dart';
import '../../l10n/extra_strings.dart';
import '../../utils/formatters.dart';
import '../reports/inventory_valuation.dart';
import 'pdf_document_helpers.dart';

/// تقرير PDF بتقييم المخزون الحالي (الكمية × تكلفة الشراء).
Future<Uint8List> buildValuationReportPdf({
  required AppStrings strings,
  required String storeName,
  required InventoryValuation valuation,
  DateTime? generatedAt,
}) async {
  final fonts = await loadPdfFonts();
  final doc = pw.Document();
  final generated = generatedAt ?? DateTime.now();
  final s = strings.t;
  final e = (String key) => extraText(strings, key);

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
      margin: const pw.EdgeInsets.all(24),
      build: (context) => <pw.Widget>[
        pdfHeader(
          fonts: fonts,
          storeName: storeName,
          title: e('report_inventory_valuation'),
          subtitle: '${e('report_generated_at')}: ${Formatters.dateTime(generated)}',
        ),
        pw.SizedBox(height: 10),
        pdfSummaryTable(fonts, <MapEntry<String, String>>[
          MapEntry<String, String>(e('col_value'), Formatters.money(valuation.totalCost)),
          MapEntry<String, String>(e('col_revenue'), Formatters.money(valuation.totalPotentialRevenue)),
          MapEntry<String, String>(e('col_profit'), Formatters.money(valuation.totalPotentialProfit)),
          MapEntry<String, String>(e('col_product'), '${valuation.rows.length}'),
        ]),
        pw.SizedBox(height: 14),
        if (valuation.rows.isEmpty)
          pdfText(e('report_no_data_yet'), fonts, size: 10)
        else
          pdfTable(
            fonts,
            <String>[
              e('col_product'),
              s('category'),
              e('col_qty'),
              s('buy_price'),
              e('col_value'),
            ],
            <List<String>>[
              for (final row in valuation.rows)
                <String>[
                  row.product.name,
                  (row.product.category ?? '').isEmpty ? '-' : row.product.category!,
                  row.quantity.toStringAsFixed(0),
                  Formatters.money(row.unitCost),
                  Formatters.money(row.totalCost),
                ],
            ],
          ),
      ],
    ),
  );
  return doc.save();
}
