import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../l10n/app_strings.dart';
import '../../l10n/extra_strings.dart';
import '../../utils/formatters.dart';
import '../reports/expiry_report.dart';
import '../reports/monthly_comparison.dart';
import '../reports/profit_report.dart';
import '../reports/top_debtors.dart';
import 'pdf_document_helpers.dart';

/// تقرير PDF شامل: الربح حسب المنتج/التصنيف، المقارنة الشهرية، أكبر المدينين، وقائمة الصلاحية.
Future<Uint8List> buildProfitReportPdf({
  required AppStrings strings,
  required String storeName,
  required ProfitReport profit,
  List<MonthlyComparisonRow> monthly = const <MonthlyComparisonRow>[],
  List<TopDebtor> debtors = const <TopDebtor>[],
  List<ExpiryRow> expiry = const <ExpiryRow>[],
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
          title: e('report_extended_title'),
          subtitle: '${e('report_generated_at')}: ${Formatters.dateTime(generated)}',
        ),
        pw.SizedBox(height: 10),
        pdfSummaryTable(fonts, <MapEntry<String, String>>[
          MapEntry<String, String>(e('col_revenue'), Formatters.money(profit.totalRevenue)),
          MapEntry<String, String>(e('col_cost'), Formatters.money(profit.totalCost)),
          MapEntry<String, String>(e('col_profit'), Formatters.money(profit.totalProfit)),
          MapEntry<String, String>(s('report_margin'), '${profit.margin.toStringAsFixed(1)}%'),
        ]),
        pw.SizedBox(height: 14),
        pdfText(e('report_profit_by_product'), fonts, size: 13, bold: true),
        pw.SizedBox(height: 6),
        if (profit.byProduct.isEmpty)
          pdfText(e('report_no_data_yet'), fonts, size: 10)
        else
          pdfTable(
            fonts,
            <String>[e('col_product'), e('col_qty'), e('col_revenue'), e('col_cost'), e('col_profit')],
            <List<String>>[
              for (final line in profit.byProduct)
                <String>[
                  line.name,
                  line.quantity.toStringAsFixed(0),
                  Formatters.money(line.revenue),
                  Formatters.money(line.cost),
                  Formatters.money(line.profit),
                ],
            ],
          ),
        pw.SizedBox(height: 14),
        pdfText(e('report_profit_by_category'), fonts, size: 13, bold: true),
        pw.SizedBox(height: 6),
        if (profit.byCategory.isEmpty)
          pdfText(e('report_no_data_yet'), fonts, size: 10)
        else
          pdfTable(
            fonts,
            <String>[e('col_category'), e('col_revenue'), e('col_cost'), e('col_profit')],
            <List<String>>[
              for (final line in profit.byCategory)
                <String>[
                  line.name,
                  Formatters.money(line.revenue),
                  Formatters.money(line.cost),
                  Formatters.money(line.profit),
                ],
            ],
          ),
        pw.SizedBox(height: 14),
        pdfText(e('report_monthly_comparison'), fonts, size: 13, bold: true),
        pw.SizedBox(height: 6),
        if (monthly.isEmpty)
          pdfText(e('report_no_data_yet'), fonts, size: 10)
        else
          pdfTable(
            fonts,
            <String>[e('col_month'), e('col_revenue'), e('col_orders'), e('col_change')],
            <List<String>>[
              for (final row in monthly)
                <String>[
                  row.key,
                  Formatters.money(row.revenue),
                  '${row.orders}',
                  row.changePercent == null ? '-' : '${row.changePercent!.toStringAsFixed(1)}%',
                ],
            ],
          ),
        pw.SizedBox(height: 14),
        pdfText(e('report_top_debtors'), fonts, size: 13, bold: true),
        pw.SizedBox(height: 6),
        if (debtors.isEmpty)
          pdfText(s('no_debts'), fonts, size: 10)
        else
          pdfTable(
            fonts,
            <String>[s('col_name'), s('phone'), e('col_debt'), e('col_share')],
            <List<String>>[
              for (final debtor in debtors)
                <String>[
                  debtor.subscriber.name,
                  debtor.subscriber.phone ?? '-',
                  Formatters.money(debtor.debt),
                  '${debtor.sharePercent.toStringAsFixed(1)}%',
                ],
            ],
          ),
        if (expiry.isNotEmpty) ...<pw.Widget>[
          pw.SizedBox(height: 14),
          pdfText(e('report_expiry_list'), fonts, size: 13, bold: true),
          pw.SizedBox(height: 6),
          pdfTable(
            fonts,
            <String>[e('col_product'), e('col_batch'), e('col_expiry'), e('col_days_left'), e('col_qty')],
            <List<String>>[
              for (final row in expiry)
                <String>[
                  row.batch.productName ?? '#${row.batch.productId}',
                  row.batch.batchNo ?? '-',
                  Formatters.date(row.batch.expiryDate),
                  '${row.daysLeft}',
                  row.batch.quantity.toStringAsFixed(0),
                ],
            ],
          ),
        ],
      ],
    ),
  );
  return doc.save();
}
