import '../../models/models.dart';

/// صف في المقارنة الشهرية: إيراد وعدد فواتير ونسبة التغير عن الشهر السابق.
class MonthlyComparisonRow {
  const MonthlyComparisonRow({
    required this.year,
    required this.month,
    required this.revenue,
    required this.orders,
    required this.changePercent,
  });

  final int year;
  final int month;
  final double revenue;
  final int orders;
  final double? changePercent;

  String get key => '$year-${month.toString().padLeft(2, '0')}';
}

/// مقارنة آخر [months] أشهر: الإيراد وعدد الفواتير والتغير عن الشهر السابق.
List<MonthlyComparisonRow> buildMonthlyComparison(
  List<Sale> sales, {
  int months = 6,
  DateTime? reference,
}) {
  final now = reference ?? DateTime.now();
  final keys = <String>[];
  final revenue = <String, double>{};
  final orders = <String, int>{};
  for (var i = months - 1; i >= 0; i--) {
    final d = DateTime(now.year, now.month - i, 1);
    final key = '${d.year}-${d.month.toString().padLeft(2, '0')}';
    keys.add(key);
    revenue[key] = 0;
    orders[key] = 0;
  }
  for (final sale in sales) {
    final key = '${sale.saleDate.year}-${sale.saleDate.month.toString().padLeft(2, '0')}';
    if (!revenue.containsKey(key)) continue;
    revenue[key] = (revenue[key] ?? 0) + sale.totalAmount;
    orders[key] = (orders[key] ?? 0) + 1;
  }
  final rows = <MonthlyComparisonRow>[];
  for (var i = 0; i < keys.length; i++) {
    final parts = keys[i].split('-');
    final current = revenue[keys[i]] ?? 0;
    double? change;
    if (i > 0) {
      final previous = revenue[keys[i - 1]] ?? 0;
      if (previous > 0) {
        change = ((current - previous) / previous) * 100;
      } else if (current > 0) {
        change = 100;
      } else {
        change = 0;
      }
    }
    rows.add(
      MonthlyComparisonRow(
        year: int.parse(parts[0]),
        month: int.parse(parts[1]),
        revenue: current,
        orders: orders[keys[i]] ?? 0,
        changePercent: change,
      ),
    );
  }
  return rows;
}
