import '../../models/models.dart';
import 'money_math.dart';

class DailyTotal {
  const DailyTotal({required this.day, required this.total});

  final DateTime day;
  final double total;

  /// تسمية قصيرة للرسم البياني (يوم/شهر).
  String get label => '${day.day}/${day.month}';
}

bool _countedSale(Sale s) => s.deletedAt == null && s.status == 'completed';

String _dayKey(DateTime day) =>
    '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

/// سلسلة إيرادات يومية لآخر [days] يوم (فواتير مكتملة فقط)، مرتبة من الأقدم للأحدث.
List<DailyTotal> buildDailySeries(
  List<Sale> sales, {
  int days = 7,
  DateTime? reference,
}) {
  final now = reference ?? DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final order = <DateTime>[];
  final totals = <String, double>{};
  for (var i = days - 1; i >= 0; i--) {
    final day = DateTime(today.year, today.month, today.day - i);
    order.add(day);
    totals[_dayKey(day)] = 0;
  }
  for (final sale in sales) {
    if (!_countedSale(sale)) continue;
    final key = _dayKey(sale.saleDate);
    if (!totals.containsKey(key)) continue;
    totals[key] = (totals[key] ?? 0) + sale.totalAmount;
  }
  return <DailyTotal>[
    for (final day in order)
      DailyTotal(day: day, total: round2(totals[_dayKey(day)] ?? 0)),
  ];
}
