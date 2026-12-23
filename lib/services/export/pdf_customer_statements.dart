import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../l10n/app_strings.dart';
import '../../l10n/extra_strings.dart';
import '../../utils/formatters.dart';
import '../reports/customer_statement.dart';
import 'pdf_document_helpers.dart';

/// تقرير PDF بكشوف حسابات العملاء: صفحة لكل عميل فيها الحركات والرصيد الختامي.
Future<Uint8List> buildStatementsReportPdf({
  required AppStrings strings,
  required String storeName,
  required List<CustomerStatement> statements,
  DateTime? generatedAt,
}) async {
  final fonts = await loadPdfFonts();
  final doc = pw.Document();
  final generated = generatedAt ?? DateTime.now();
  final title = extraText(strings, 'report_customer_statements');

  if (statements.isEmpty) {
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
        margin: const pw.EdgeInsets.all(24),
        build: (context) => <pw.Widget>[
          pdfHeader(
            fonts: fonts,
            storeName: storeName,
            title: title,
            subtitle: '${extraText(strings, 'report_generated_at')}: ${Formatters.dateTime(generated)}',
          ),
          pw.SizedBox(height: 16),
          pdfText(extraText(strings, 'report_no_data_yet'), fonts, size: 11),
        ],
      ),
    );
    return doc.save();
  }

  for (final statement in statements) {
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
        margin: const pw.EdgeInsets.all(24),
        build: (context) => <pw.Widget>[
          pdfHeader(
            fonts: fonts,
            storeName: storeName,
            title: title,
            subtitle:
                '${extraText(strings, 'report_generated_at')}: ${Formatters.dateTime(generated)} • ${statement.subscriber.name}',
          ),
          pw.SizedBox(height: 8),
          pdfText(
            statement.subscriber.phone ?? '',
            fonts,
            size: 10,
            color: PdfColors.grey700,
          ),
          pw.SizedBox(height: 8),
          if (statement.isEmpty)
            pdfText(extraText(strings, 'report_no_data_yet'), fonts, size: 10)
          else
            pdfTable(
              fonts,
              <String>[
                extraText(strings, 'col_date'),
                extraText(strings, 'col_statement_desc'),
                extraText(strings, 'col_debit'),
                extraText(strings, 'col_credit'),
                extraText(strings, 'col_balance'),
              ],
              <List<String>>[
                for (var i = 0; i < statement.lines.length; i++)
                  <String>[
                    Formatters.date(statement.lines[i].date),
                    statement.lines[i].label,
                    statement.lines[i].debit.toStringAsFixed(2),
                    statement.lines[i].credit.toStringAsFixed(2),
                    _runningBalance(statement, i).toStringAsFixed(2),
                  ],
              ],
            ),
          pw.SizedBox(height: 12),
          pdfSummaryTable(fonts, <MapEntry<String, String>>[
            MapEntry<String, String>(
              extraText(strings, 'col_debit'),
              Formatters.money(statement.totalDebit),
            ),
            MapEntry<String, String>(
              extraText(strings, 'col_credit'),
              Formatters.money(statement.totalCredit),
            ),
            MapEntry<String, String>(
              extraText(strings, 'col_balance'),
              Formatters.money(statement.closingBalance),
            ),
          ]),
        ],
      ),
    );
  }
  return doc.save();
}

double _runningBalance(CustomerStatement statement, int index) {
  var balance = 0.0;
  for (var i = 0; i <= index && i < statement.lines.length; i++) {
    balance += statement.lines[i].debit - statement.lines[i].credit;
  }
  return balance;
}
