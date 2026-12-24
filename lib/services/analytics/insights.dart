import '../../models/models.dart';
import 'due_subscribers.dart';
import 'monthly_series.dart';
import 'peak_hours.dart';
import 'stock_alerts.dart';
import 'top_products.dart';
import 'trend.dart';

enum InsightType {
  salesUp,
  salesDown,
  noSalesThisMonth,
  lowStock,
  outOfStock,
  debtsHigh,
  expiringSoon,
  topProduct,
  peakHour,
}

class Insight {
  const Insight({required this.type, this.number = 0, this.text = ''});
  final InsightType type;
  final double number;
  final String text;
}

List<Insight> buildInsights({
  required List<Sale> sales,
  required List<Product> products,
  required List<Subscriber> subscribers,
  double totalDebts = 0,
  int debtorsCount = 0,
  List<SaleItem> saleItems = const <SaleItem>[],
  int expiringWithinDays = 7,
  DateTime? now,
}) {
  final reference = now ?? DateTime.now();
  final insights = <Insight>[];

  final pair = monthlyComparison(sales, reference: reference);
  final trend = GrowthTrend(current: pair.current, previous: pair.previous);
  if (pair.current == 0 && pair.previous == 0) {
    insights.add(const Insight(type: InsightType.noSalesThisMonth));
  } else if (trend.isUp) {
    insights.add(Insight(type: InsightType.salesUp, number: trend.percent));
  } else if (trend.isDown) {
    insights.add(Insight(type: InsightType.salesDown, number: trend.percent.abs()));
  }

  final alerts = analyzeStock(products);
  final outCount = alerts.where((a) => a.level == StockAlertLevel.out).length;
  final lowCount = alerts.where((a) => a.level == StockAlertLevel.low).length;
  if (outCount > 0) {
    insights.add(Insight(type: InsightType.outOfStock, number: outCount.toDouble()));
  }
  if (lowCount > 0) {
    insights.add(Insight(type: InsightType.lowStock, number: lowCount.toDouble()));
  }

  if (totalDebts > 0 && debtorsCount > 0) {
    insights.add(Insight(type: InsightType.debtsHigh, number: totalDebts, text: '$debtorsCount'));
  }

  final due = subscribersDueSoon(
    subscribers,
    withinDays: expiringWithinDays,
    now: reference,
    includeOverdue: false,
  );
  if (due.isNotEmpty) {
    insights.add(Insight(type: InsightType.expiringSoon, number: due.length.toDouble(), text: '$expiringWithinDays'));
  }

  if (saleItems.isNotEmpty) {
    final top = topProductsByQuantity(saleItems, limit: 1);
    if (top.isNotEmpty) {
      insights.add(Insight(type: InsightType.topProduct, text: top.first.name));
    }
  }

  final peak = peakSalesHour(sales);
  if (peak != null) {
    insights.add(
      Insight(type: InsightType.peakHour, number: peak.hour.toDouble(), text: '${peak.orders}'),
    );
  }

  return insights;
}
