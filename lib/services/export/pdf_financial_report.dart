import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../l10n/app_strings.dart';
import '../../models/models.dart';
import '../../utils/formatters.dart';
import '../analytics/report_summary.dart';
import '../analytics/top_products.dart';
import 'pdf_document_helpers.dart';

/// تقرير مالي PDF: ملخص الأرقام + جدول الفواتير + الأكثر مبيعاً.
Future<Uint8List> buildFinancialReportPdf({
  required AppStrings strings,
  required String storeName,
  required String periodLabel,
  required ReportSummary summary,
  required double purchases,
  required List<Sale> sales,
  required List<SaleItem> items,
}) async {
  final fonts = await loadPdfFonts();
  final doc = pw.Document();
  final s = strings.t;
  final profit = summary.revenue - purchases;
  final margin = summary.revenue > 0 ? (profit / summary.revenue) * 100 : 0.0;
  final top = topProductsByRevenue(items, limit: 10);

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
      margin: const pw.EdgeInsets.all(24),
      build: (context) => <pw.Widget>[
        pw.Header(
          level: 0,
          child: pdfHeader(
            fonts: fonts,
            storeName: storeName,
            title: s('report_pdf_financial_title'),
            subtitle: '${s('report_period')}: $periodLabel • ${Formatters.dateTime(DateTime.now())}',
          ),
        ),
        pw.SizedBox(height: 10),
        pdfSummaryTable(fonts, <MapEntry<String, String>>[
          MapEntry<String, String>(s('report_revenue'), Formatters.money(summary.revenue)),
          MapEntry<String, String>(s('report_purchases'), Formatters.money(purchases)),
          MapEntry<String, String>(s('report_profit'), Formatters.money(profit)),
          MapEntry<String, String>(s('report_margin'), '${margin.toStringAsFixed(1)}%'),
          MapEntry<String, String>(s('kpi_sales_count'), '${summary.salesCount}'),
          MapEntry<String, String>(s('debts_average'), Formatters.money(summary.averageSale)),
          MapEntry<String, String>(s('kpi_debts'), Formatters.money(summary.totalRemaining)),
        ]),
        pw.SizedBox(height: 16),
        pdfText(s('sales_title'), fonts, size: 13, bold: true),
        pw.SizedBox(height: 6),
        if (sales.isEmpty)
          pdfText(s('sales_empty'), fonts, size: 10)
        else
          pdfTable(
            fonts,
            <String>[s('invoice_number'), s('pos_customer'), s('sale_date'), s('grand_total'), s('pos_paid'), s('pos_remaining')],
            <List<String>>[
              for (final sale in sales)
                <String>[
                  sale.invoiceNumber,
                  sale.customerName ?? '-',
                  Formatters.dateTime(sale.saleDate),
                  Formatters.money(sale.totalAmount),
                  Formatters.money(sale.paidAmount),
                  Formatters.money(sale.remainingAmount),
                ],
            ],
          ),
        pw.SizedBox(height: 16),
        pdfText(s('report_top_products'), fonts, size: 13, bold: true),
        pw.SizedBox(height: 6),
        if (top.isEmpty)
          pdfText(s('no_data_yet'), fonts, size: 10)
        else
          pdfTable(
            fonts,
            <String>[s('product_name'), s('report_units_sold'), s('price')],
            <List<String>>[
              for (final product in top)
                <String>[
                  product.name,
                  product.quantity.toStringAsFixed(0),
                  Formatters.money(product.revenue),
                ],
            ],
          ),
      ],
    ),
  );
  return doc.save();
}
