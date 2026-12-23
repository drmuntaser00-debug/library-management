import 'package:excel/excel.dart';

import '../../l10n/app_strings.dart';
import '../../l10n/extra_strings.dart';
import '../../utils/formatters.dart';
import '../reports/expiry_report.dart';
import '../reports/inventory_valuation.dart';
import '../reports/profit_report.dart';
import '../reports/top_debtors.dart';
import 'excel_helpers.dart';

/// تصدير تقييم المخزون إلى Excel.
List<int> buildValuationExcel(InventoryValuation valuation, AppStrings strings) {
  final e = (String key) => extraText(strings, key);
  return encodeExcelSheet(
    e('report_inventory_valuation'),
    <String>[e('col_product'), strings.t('category'), e('col_qty'), strings.t('buy_price'), e('col_value')],
    <List<CellValue?>>[
      for (final row in valuation.rows)
        <CellValue?>[
          TextCellValue(row.product.name),
          TextCellValue(row.product.category ?? ''),
          DoubleCellValue(row.quantity),
          DoubleCellValue(row.unitCost),
          DoubleCellValue(row.totalCost),
        ],
    ],
  );
}

/// تصدير الربح حسب المنتج إلى Excel.
List<int> buildProfitExcel(ProfitReport report, AppStrings strings) {
  final e = (String key) => extraText(strings, key);
  return encodeExcelSheet(
    e('report_profit_by_product'),
    <String>[e('col_product'), e('col_qty'), e('col_revenue'), e('col_cost'), e('col_profit')],
    <List<CellValue?>>[
      for (final line in report.byProduct)
        <CellValue?>[
          TextCellValue(line.name),
          DoubleCellValue(line.quantity),
          DoubleCellValue(line.revenue),
          DoubleCellValue(line.cost),
          DoubleCellValue(line.profit),
        ],
    ],
  );
}

/// تصدير أكبر المدينين إلى Excel.
List<int> buildTopDebtorsExcel(List<TopDebtor> debtors, AppStrings strings) {
  final e = (String key) => extraText(strings, key);
  return encodeExcelSheet(
    e('report_top_debtors'),
    <String>[strings.t('col_name'), strings.t('phone'), e('col_debt'), e('col_share')],
    <List<CellValue?>>[
      for (final debtor in debtors)
        <CellValue?>[
          TextCellValue(debtor.subscriber.name),
          TextCellValue(debtor.subscriber.phone ?? ''),
          DoubleCellValue(debtor.debt),
          DoubleCellValue(debtor.sharePercent),
        ],
    ],
  );
}

/// تصدير قائمة الصلاحية إلى Excel.
List<int> buildExpiryExcel(List<ExpiryRow> rows, AppStrings strings) {
  final e = (String key) => extraText(strings, key);
  return encodeExcelSheet(
    e('report_expiry_list'),
    <String>[e('col_product'), e('col_batch'), e('col_expiry'), e('col_days_left'), e('col_qty')],
    <List<CellValue?>>[
      for (final row in rows)
        <CellValue?>[
          TextCellValue(row.batch.productName ?? '#${row.batch.productId}'),
          TextCellValue(row.batch.batchNo ?? ''),
          TextCellValue(Formatters.date(row.batch.expiryDate)),
          DoubleCellValue(row.daysLeft.toDouble()),
          DoubleCellValue(row.batch.quantity),
        ],
    ],
  );
}
