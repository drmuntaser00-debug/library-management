import '../../models/models.dart';
import 'money_math.dart';

class MonthlyTotal {
  const MonthlyTotal({required this.year, required this.month, required this.total});
  final int year;
  final int month;
  final double total;

  String get key => '$year-${month.toString().padLeft(2, '0')}';
}

bool _countedSale(Sale s) => s.deletedAt == null && s.status == 'completed';

/// سلسلة إيرادات شهرية مرتبة من الأقدم للأحدث لآخر [months] شهراً (فواتير مكتملة فقط).
List<MonthlyTotal> buildMonthlySeries(
  List<Sale> sales, {
  int months = 6,
  DateTime? reference,
}) {
  final now = reference ?? DateTime.now();
  final totals = <String, double>{};
  final order = <String>[];
  for (var i = months - 1; i >= 0; i--) {
    final d = DateTime(now.year, now.month - i, 1);
    final key = '${d.year}-${d.month.toString().padLeft(2, '0')}';
    totals[key] = 0;
    order.add(key);
  }
  final start = DateTime(now.year, now.month - (months - 1), 1);
  final end = DateTime(now.year, now.month + 1, 1);
  for (final sale in sales) {
    if (!_countedSale(sale)) continue;
    if (sale.saleDate.isBefore(start) || !sale.saleDate.isBefore(end)) continue;
    final key = '${sale.saleDate.year}-${sale.saleDate.month.toString().padLeft(2, '0')}';
    if (totals.containsKey(key)) {
      totals[key] = (totals[key] ?? 0) + sale.totalAmount;
    }
  }
  return order.map((key) {
    final parts = key.split('-');
    return MonthlyTotal(
      year: int.parse(parts[0]),
      month: int.parse(parts[1]),
      total: round2(totals[key] ?? 0),
    );
  }).toList();
}

/// مقارنة الشهر الحالي بالشهر السابق (فواتير مكتملة فقط).
GrowthTrendPair monthlyComparison(List<Sale> sales, {DateTime? reference}) {
  final now = reference ?? DateTime.now();
  final prev = DateTime(now.year, now.month - 1, 1);
  var current = 0.0;
  var previous = 0.0;
  for (final sale in sales) {
    if (!_countedSale(sale)) continue;
    if (sale.saleDate.year == now.year && sale.saleDate.month == now.month) {
      current += sale.totalAmount;
    } else if (sale.saleDate.year == prev.year && sale.saleDate.month == prev.month) {
      previous += sale.totalAmount;
    }
  }
  return GrowthTrendPair(current: round2(current), previous: round2(previous));
}

class GrowthTrendPair {
  const GrowthTrendPair({required this.current, required this.previous});
  final double current;
  final double previous;
}
