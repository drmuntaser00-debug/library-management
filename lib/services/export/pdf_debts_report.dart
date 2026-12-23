import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../l10n/app_strings.dart';
import '../../utils/formatters.dart';
import '../analytics/debt_risk.dart';
import 'pdf_document_helpers.dart';

/// تقرير الديون PDF: مرتب حسب أولوية التحصيل.
Future<Uint8List> buildDebtsReportPdf({
  required AppStrings strings,
  required String storeName,
  required List<DebtRisk> debts,
  required double totalDebts,
}) async {
  final fonts = await loadPdfFonts();
  final doc = pw.Document();
  final s = strings.t;
  String riskLabel(int score) {
    if (score >= 60) return s('risk_high');
    if (score >= 30) return s('risk_medium');
    return s('risk_low');
  }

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
            title: s('report_pdf_debts_title'),
            subtitle: '${Formatters.dateTime(DateTime.now())} • ${s('debts_debtors')}: ${debts.length}',
          ),
        ),
        pw.SizedBox(height: 10),
        pdfSummaryTable(fonts, <MapEntry<String, String>>[
          MapEntry<String, String>(s('debts_total'), Formatters.money(totalDebts)),
          MapEntry<String, String>(s('debts_debtors'), '${debts.length}'),
        ]),
        pw.SizedBox(height: 14),
        if (debts.isEmpty)
          pdfText(s('no_debts'), fonts, size: 10)
        else
          pdfTable(
            fonts,
            <String>[s('col_name'), s('phone'), s('debt_label'), s('risk_level'), s('col_overdue_days')],
            <List<String>>[
              for (final entry in debts)
                <String>[
                  entry.subscriber.name,
                  entry.subscriber.phone ?? '-',
                  Formatters.money(entry.subscriber.debts),
                  riskLabel(entry.score),
                  '${entry.overdueDays}',
                ],
            ],
          ),
      ],
    ),
  );
  return doc.save();
}
