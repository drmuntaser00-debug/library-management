import 'package:excel/excel.dart';

import '../../l10n/app_strings.dart';
import '../../models/models.dart';
import 'excel_helpers.dart';

/// تصدير المنتجات إلى Excel (.xlsx).
List<int> buildProductsExcel(List<Product> products, AppStrings strings) {
  final s = strings.t;
  return encodeExcelSheet(
    s('tools_csv_products'),
    <String>[
      s('col_id'),
      s('product_name'),
      s('barcode'),
      s('category'),
      s('buy_price'),
      s('sell_price'),
      s('stock_qty'),
      s('min_stock'),
      s('unit'),
    ],
    <List<CellValue?>>[
      for (final product in products)
        <CellValue?>[
          TextCellValue('${product.id ?? ''}'),
          TextCellValue(product.name),
          TextCellValue(product.barcode ?? ''),
          TextCellValue(product.category ?? ''),
          DoubleCellValue(product.buyPrice),
          DoubleCellValue(product.sellPrice),
          DoubleCellValue(product.stock),
          DoubleCellValue(product.minStock),
          TextCellValue(product.unit),
        ],
    ],
  );
}
