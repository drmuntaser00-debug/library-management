import 'package:excel/excel.dart';

import '../../l10n/app_strings.dart';
import '../../models/models.dart';
import '../../utils/formatters.dart';
import 'excel_helpers.dart';

/// تصدير المشتركين إلى Excel (.xlsx).
List<int> buildSubscribersExcel(List<Subscriber> subscribers, AppStrings strings) {
  final s = strings.t;
  return encodeExcelSheet(
    s('tools_csv_subscribers'),
    <String>[
      s('col_id'),
      s('col_name'),
      s('phone'),
      s('status_label'),
      s('subscription_amount'),
      s('end_date'),
      s('debt_label'),
    ],
    <List<CellValue?>>[
      for (final subscriber in subscribers)
        <CellValue?>[
          TextCellValue('${subscriber.id ?? ''}'),
          TextCellValue(subscriber.name),
          TextCellValue(subscriber.phone ?? ''),
          TextCellValue(s('status_${subscriber.status}')),
          DoubleCellValue(subscriber.subscriptionAmount),
          TextCellValue(Formatters.date(subscriber.endDate)),
          DoubleCellValue(subscriber.debts),
        ],
    ],
  );
}
