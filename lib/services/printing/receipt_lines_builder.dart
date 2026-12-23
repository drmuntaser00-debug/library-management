import '../../models/models.dart';
import '../../utils/formatters.dart';
import 'receipt_layout.dart';

/// يبني سطور إيصال بيع كاملة جاهزة للمعاينة والطباعة الحرارية.
List<ReceiptLine> buildSaleReceiptLines({
  required Sale sale,
  required List<SaleItem> items,
  required String storeName,
  int paperWidthMm = 80,
  bool includeQr = true,
}) {
  final width = charsPerLineForPaperWidth(paperWidthMm);
  final lines = <ReceiptLine>[
    ReceiptLine(storeName, bold: true, align: ReceiptAlign.center, doubleHeight: true),
    ReceiptLine(sale.invoiceNumber, align: ReceiptAlign.center),
    ReceiptLine(Formatters.dateTime(sale.saleDate), align: ReceiptAlign.center),
    const ReceiptLine('--------------------------------'),
  ];
  if ((sale.customerName ?? '').isNotEmpty) {
    lines.add(ReceiptLine(sale.customerName!));
  }
  for (final item in items) {
    for (final wrapped in wrapText(item.productName, width)) {
      lines.add(ReceiptLine(wrapped));
    }
    lines.add(
      ReceiptLine(
        twoColumnLine(
          '${item.quantity.toStringAsFixed(1)} x ${Formatters.money(item.unitPrice)}',
          Formatters.money(item.total),
          width,
        ),
      ),
    );
  }
  lines.add(const ReceiptLine('--------------------------------'));
  lines.add(ReceiptLine(twoColumnLine('Subtotal', Formatters.money(sale.subtotal), width)));
  if (sale.discount > 0) {
    lines.add(ReceiptLine(twoColumnLine('Discount', '- ${Formatters.money(sale.discount)}', width)));
  }
  if (sale.taxAmount > 0) {
    lines.add(ReceiptLine(twoColumnLine('Tax', Formatters.money(sale.taxAmount), width)));
  }
  lines.add(ReceiptLine(twoColumnLine('TOTAL', Formatters.money(sale.totalAmount), width), bold: true, doubleHeight: true));
  lines.add(ReceiptLine(twoColumnLine('Paid', Formatters.money(sale.paidAmount), width)));
  if (sale.remainingAmount > 0) {
    lines.add(ReceiptLine(twoColumnLine('Remaining', Formatters.money(sale.remainingAmount), width), bold: true));
  }
  if (includeQr) {
    lines.add(ReceiptLine('QR:${sale.invoiceNumber}', align: ReceiptAlign.center));
  }
  return lines;
}
