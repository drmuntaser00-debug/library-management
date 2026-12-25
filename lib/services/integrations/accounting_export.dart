import 'dart:convert';

import '../../models/models.dart';
import '../../utils/formatters.dart';
import '../../l10n/ui_strings.dart';

/// تصدير محاسبي للبرامج الخارجية (Excel/CSV أو API):
/// ملف مبيعات مفصّل، وقيود يومية مدين/دائن، وحمولة JSON جاهزة للـAPI.
class AccountingExport {
  const AccountingExport._();

  static String salesCsv(List<Sale> sales, List<SaleItem> items) {
    final buffer = StringBuffer();
    buffer.writeln('invoice,customer,date,total,paid,remaining,discount,tax,payment_method');
    for (final sale in sales) {
      buffer.writeln(<String>[
        _csv(sale.invoiceNumber),
        _csv(sale.customerName ?? ''),
        _csv(Formatters.dateTime(sale.saleDate)),
        sale.totalAmount.toStringAsFixed(2),
        sale.paidAmount.toStringAsFixed(2),
        sale.remainingAmount.toStringAsFixed(2),
        sale.discount.toStringAsFixed(2),
        sale.taxAmount.toStringAsFixed(2),
        sale.paymentMethod,
      ].join(','));
    }
    buffer.writeln();
    buffer.writeln('invoice,item,quantity,unit_price,total');
    for (final item in items) {
      buffer.writeln(<String>[
        item.saleId.toString(),
        _csv(item.productName),
        item.quantity.toStringAsFixed(2),
        item.unitPrice.toStringAsFixed(2),
        item.total.toStringAsFixed(2),
      ].join(','));
    }
    return buffer.toString();
  }

  /// قيود يومية مبسطة: من ح/النقدية (أو العملاء) إلى ح/الإيراد والضريبة.
  static String journalCsv(
    List<Sale> sales, {
    String cashAccount = '1000',
    String receivableAccount = '1100',
    String revenueAccount = '4000',
    String taxAccount = '2100',
  }) {
    final buffer = StringBuffer();
    buffer.writeln('date,reference,account,debit,credit,memo');
    for (final sale in sales) {
      final date = Formatters.date(sale.saleDate);
      final memo = _csv(tr('note_invoice', <String, Object>{'n': sale.invoiceNumber}));
      if (sale.paidAmount > 0) {
        buffer.writeln('$date,${_csv(sale.invoiceNumber)},$cashAccount,${sale.paidAmount.toStringAsFixed(2)},0,$memo');
      }
      if (sale.remainingAmount > 0) {
        buffer.writeln('$date,${_csv(sale.invoiceNumber)},$receivableAccount,${sale.remainingAmount.toStringAsFixed(2)},0,$memo');
      }
      final net = sale.totalAmount - sale.taxAmount;
      buffer.writeln('$date,${_csv(sale.invoiceNumber)},$revenueAccount,0,${net.toStringAsFixed(2)},$memo');
      if (sale.taxAmount > 0) {
        buffer.writeln('$date,${_csv(sale.invoiceNumber)},$taxAccount,0,${sale.taxAmount.toStringAsFixed(2)},$memo');
      }
    }
    return buffer.toString();
  }

  /// حمولة JSON لربط محاسبي عبر API (تُرسل عند توفر الإنترنت).
  static String apiPayload(List<Sale> sales) => jsonEncode(<String, dynamic>{
        'source': 'erp-offline',
        'currency': 'EGP',
        'generatedAt': DateTime.now().toUtc().toIso8601String(),
        'invoices': <Map<String, dynamic>>[
          for (final sale in sales)
            <String, dynamic>{
              'number': sale.invoiceNumber,
              'date': sale.saleDate.toUtc().toIso8601String(),
              'customer': sale.customerName,
              'subtotal': sale.subtotal,
              'discount': sale.discount,
              'tax': sale.taxAmount,
              'total': sale.totalAmount,
              'paid': sale.paidAmount,
              'remaining': sale.remainingAmount,
              'paymentMethod': sale.paymentMethod,
            },
        ],
      });

  static String _csv(String value) {
    final clean = value.replaceAll('"', '""');
    return clean.contains(',') || clean.contains('"') ? '"$clean"' : clean;
  }
}
