import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../l10n/app_strings.dart';
import '../../models/models.dart';
import '../../utils/formatters.dart';
import 'pdf_document_helpers.dart';

/// قائمة المشتركين PDF.
Future<Uint8List> buildSubscribersReportPdf({
  required AppStrings strings,
  required String storeName,
  required List<Subscriber> subscribers,
}) async {
  final fonts = await loadPdfFonts();
  final doc = pw.Document();
  final s = strings.t;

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
            title: s('report_pdf_subscribers_title'),
            subtitle: '${Formatters.dateTime(DateTime.now())} • ${subscribers.length}',
          ),
        ),
        pw.SizedBox(height: 10),
        if (subscribers.isEmpty)
          pdfText(s('no_subscribers'), fonts, size: 10)
        else
          pdfTable(
            fonts,
            <String>[
              s('col_name'),
              s('phone'),
              s('status_label'),
              s('subscription_amount'),
              s('end_date'),
              s('debt_label'),
            ],
            <List<String>>[
              for (final subscriber in subscribers)
                <String>[
                  subscriber.name,
                  subscriber.phone ?? '-',
                  s('status_${subscriber.status}'),
                  Formatters.money(subscriber.subscriptionAmount),
                  Formatters.date(subscriber.endDate),
                  Formatters.money(subscriber.debts),
                ],
            ],
          ),
      ],
    ),
  );
  return doc.save();
}
