import '../../models/models.dart';
import '../../utils/formatters.dart';
import 'code39.dart';
import 'receipt_layout.dart';

String _qtyLabel(double quantity) {
  if (quantity == quantity.roundToDouble()) return quantity.toStringAsFixed(0);
  return quantity.toStringAsFixed(2);
}

/// يبني سطور إيصال بيع كاملة جاهزة للمعاينة والطباعة الحرارية.
///
/// [paperWidthMm] = 80 ينتج عرض 42 عموداً (الافتراضي) و58 ينتج 32 عموداً.
/// يشمل رقم الفاتورة والبنود (مع خصم البند لو موجود) والمجموع والخصم والضريبة
/// والإجمالي والمدفوع والفكة والمتبقي وباركود Code 39 برقم الفاتورة.
List<ReceiptLine> buildSaleReceiptLines({
  required Sale sale,
  required List<SaleItem> items,
  required String storeName,
  int paperWidthMm = 80,
  bool includeQr = true,
  bool includeBarcode = true,
  double? changeAmount,
}) {
  final width = charsPerLineForPaperWidth(paperWidthMm);
  final sep = separatorLine(width);
  final tendered = sale.tenderedAmount > sale.paidAmount ? sale.tenderedAmount : sale.paidAmount;
  final change = changeAmount ?? sale.changeAmount;
  final lines = <ReceiptLine>[
    ReceiptLine(storeName, bold: true, align: ReceiptAlign.center, doubleHeight: true),
    ReceiptLine(sale.invoiceNumber, align: ReceiptAlign.center),
    ReceiptLine(Formatters.dateTime(sale.saleDate), align: ReceiptAlign.center),
    if ((sale.userName ?? '').trim().isNotEmpty)
      ReceiptLine('By: ${sale.userName!.trim()}', align: ReceiptAlign.center),
    ReceiptLine(sep),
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
          '${_qtyLabel(item.quantity)} x ${Formatters.money(item.unitPrice)}',
          Formatters.money(item.total),
          width,
        ),
      ),
    );
    if (item.discount > 0) {
      final pct = item.discountPercent > 0
          ? ' (${item.discountPercent.toStringAsFixed(0)}%)'
          : '';
      lines.add(
        ReceiptLine(
          twoColumnLine(
            '  Discount$pct',
            '- ${Formatters.money(item.discount)}',
            width,
          ),
        ),
      );
    }
  }
  lines.add(ReceiptLine(sep));
  lines.add(ReceiptLine(twoColumnLine('Subtotal', Formatters.money(sale.subtotal), width)));
  if (sale.discount > 0) {
    lines.add(ReceiptLine(twoColumnLine('Discount', '- ${Formatters.money(sale.discount)}', width)));
  }
  if (sale.taxAmount > 0) {
    lines.add(ReceiptLine(twoColumnLine('Tax', Formatters.money(sale.taxAmount), width)));
  }
  lines.add(
    ReceiptLine(
      twoColumnLine('TOTAL', Formatters.money(sale.totalAmount), width),
      bold: true,
      doubleHeight: true,
    ),
  );
  lines.add(ReceiptLine(twoColumnLine('Paid', Formatters.money(tendered), width)));
  if (change > 0) {
    lines.add(ReceiptLine(twoColumnLine('Change', Formatters.money(change), width)));
  }
  if (sale.remainingAmount > 0) {
    lines.add(
      ReceiptLine(
        twoColumnLine('Remaining', Formatters.money(sale.remainingAmount), width),
        bold: true,
      ),
    );
  }
  if (includeBarcode) {
    lines.add(
      ReceiptLine(
        encodeCode39Text(sale.invoiceNumber),
        align: ReceiptAlign.center,
        barcode: true,
      ),
    );
  }
  if (includeQr) {
    lines.add(ReceiptLine('QR:${sale.invoiceNumber}', align: ReceiptAlign.center));
  }
  return lines;
}

/// الإيصال كـنص حراري عادي بعرض ثابت: 42 عموداً لورق 80mm (أو 32 لورق 58mm).
/// كل سطر لا يتجاوز عرض الورق، والسطور المتوسطة تُوسَّط بمسافات.
String buildSaleReceiptPlainText({
  required Sale sale,
  required List<SaleItem> items,
  required String storeName,
  int paperWidthMm = 80,
  bool includeQr = false,
  bool includeBarcode = true,
  bool centerBlock = true,
  double? changeAmount,
}) {
  final width = charsPerLineForPaperWidth(paperWidthMm);
  final lines = buildSaleReceiptLines(
    sale: sale,
    items: items,
    storeName: storeName,
    paperWidthMm: paperWidthMm,
    includeQr: includeQr,
    includeBarcode: includeBarcode,
    changeAmount: changeAmount,
  );
  final buffer = StringBuffer();
  for (final line in lines) {
    final text = (centerBlock && line.align == ReceiptAlign.center)
        ? centerLine(line.text, width)
        : line.text;
    buffer.writeln(text);
  }
  return buffer.toString();
}
