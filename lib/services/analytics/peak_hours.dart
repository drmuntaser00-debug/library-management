import '../../models/models.dart';

class PeakHourResult {
  const PeakHourResult({required this.hour, required this.revenue, required this.orders});

  final int hour;
  final double revenue;
  final int orders;
}

bool _counted(Sale s, bool Function(Sale)? include) =>
    include != null ? include(s) : s.deletedAt == null && s.status == 'completed';

Map<int, double> hourlyRevenue(List<Sale> sales, {bool Function(Sale)? include}) {
  final map = <int, double>{};
  for (final sale in sales) {
    if (!_counted(sale, include)) continue;
    final hour = sale.saleDate.hour;
    map[hour] = (map[hour] ?? 0) + sale.totalAmount;
  }
  return map;
}

/// أكثر ساعة إيراداً؛ عند التعادل تفوز الساعة الأبكر.
PeakHourResult? peakSalesHour(List<Sale> sales, {bool Function(Sale)? include}) {
  final totals = hourlyRevenue(sales, include: include);
  if (totals.isEmpty) return null;
  final hours = totals.keys.toList()..sort();
  var bestHour = hours.first;
  var best = totals[bestHour]!;
  for (final hour in hours.skip(1)) {
    final value = totals[hour]!;
    if (value > best) {
      best = value;
      bestHour = hour;
    }
  }
  final orders = sales
      .where((s) => _counted(s, include) && s.saleDate.hour == bestHour)
      .length;
  return PeakHourResult(hour: bestHour, revenue: best, orders: orders);
}
