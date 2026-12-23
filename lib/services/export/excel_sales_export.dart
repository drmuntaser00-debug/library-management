import 'package:excel/excel.dart';

import '../../l10n/app_strings.dart';
import '../../models/models.dart';
import '../../utils/formatters.dart';
import 'excel_helpers.dart';

/// تصدير المبيعات إلى Excel (.xlsx).
List<int> buildSalesExcel(List<Sale> sales, AppStrings strings) {
  final s = strings.t;
  return encodeExcelSheet(
    s('tools_csv_sales'),
    <String>[
      s('invoice_number'),
      s('pos_customer'),
      s('sale_date'),
      s('subtotal'),
      s('discount'),
      s('tax'),
      s('grand_total'),
      s('pos_paid'),
      s('pos_remaining'),
      s('payment_method'),
    ],
    <List<CellValue?>>[
      for (final sale in sales)
        <CellValue?>[
          TextCellValue(sale.invoiceNumber),
          TextCellValue(sale.customerName ?? ''),
          TextCellValue(Formatters.dateTime(sale.saleDate)),
          DoubleCellValue(sale.subtotal),
          DoubleCellValue(sale.discount),
          DoubleCellValue(sale.taxAmount),
          DoubleCellValue(sale.totalAmount),
          DoubleCellValue(sale.paidAmount),
          DoubleCellValue(sale.remainingAmount),
          TextCellValue(sale.paymentMethod),
        ],
    ],
  );
}
