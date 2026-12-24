import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/models/models.dart';
import 'package:library_management/services/analytics/arabic_text.dart';
import 'package:library_management/services/analytics/debt_risk.dart';
import 'package:library_management/services/analytics/due_subscribers.dart';
import 'package:library_management/services/analytics/fuzzy_search.dart';
import 'package:library_management/services/analytics/insights.dart';
import 'package:library_management/services/analytics/monthly_series.dart';
import 'package:library_management/services/analytics/renewal_risk.dart';
import 'package:library_management/services/analytics/reorder_planner.dart';
import 'package:library_management/services/analytics/report_summary.dart';
import 'package:library_management/services/analytics/stock_alerts.dart';
import 'package:library_management/services/analytics/top_products.dart';
import 'package:library_management/services/analytics/trend.dart';

void main() {
  final DateTime now = DateTime(2026, 3, 15);

  Sale sale(double total, DateTime date) => Sale(
        invoiceNumber: 'INV-$total',
        totalAmount: total,
        saleDate: date,
        createdAt: date,
        updatedAt: date,
      );

  Product product(int id, {double stock = 0, double minStock = 0, double price = 10}) =>
      Product(
        id: id,
        name: 'P$id',
        stock: stock,
        minStock: minStock,
        buyPrice: price,
        sellPrice: price * 2,
        createdAt: now,
        updatedAt: now,
      );

  Subscriber subscriber(int id, {double debts = 0, double amount = 100, DateTime? end, DateTime? lastPay}) =>
      Subscriber(
        id: id,
        name: 'S$id',
        debts: debts,
        subscriptionAmount: amount,
        registrationDate: DateTime(2026, 1, 1),
        endDate: end,
        lastPaymentDate: lastPay,
        createdAt: now,
        updatedAt: now,
      );

  test('normalizeArabic unifies letters and digits', () {
    expect(normalizeArabic('أحمد  إبراهيم'), 'احمد ابراهيم');
    expect(normalizeArabic('مَكْتَبَة'), 'مكتبه');
    expect(normalizeArabic('٢٠٢٦'), '2026');
  });

  test('fuzzyScore prefers exact and prefix matches', () {
    expect(fuzzyScore('احمد', 'احمد'), 100);
    expect(fuzzyScore('احمد', 'احمد علي'), 92);
    expect(fuzzyScore('مكتب', 'مكتبة النور'), greaterThan(50));
    expect(fuzzyScore('xyz', 'احمد'), lessThan(40));
  });

  test('editDistance basic', () {
    expect(editDistance('kitten', 'sitting'), 3);
    expect(editDistance('same', 'same'), 0);
  });

  test('GrowthTrend computes percent and direction', () {
    final up = GrowthTrend(current: 150, previous: 100);
    expect(up.percent, 50);
    expect(up.isUp, isTrue);
    final down = GrowthTrend(current: 50, previous: 100);
    expect(down.percent, -50);
    expect(down.isDown, isTrue);
    expect(GrowthTrend(current: 10, previous: 0).percent, 100);
  });

  test('buildMonthlySeries orders months and sums totals', () {
    final series = buildMonthlySeries(
      [sale(100, DateTime(2026, 3, 2)), sale(50, DateTime(2026, 2, 10))],
      months: 3,
      reference: now,
    );
    expect(series.length, 3);
    expect(series[1].key, '2026-02');
    expect(series[1].total, 50);
    expect(series[2].total, 100);
  });

  test('topProducts aggregates by product', () {
    final items = <SaleItem>[
      SaleItem(saleId: 1, productId: 1, productName: 'A', quantity: 2, unitPrice: 10, total: 20, createdAt: now),
      SaleItem(saleId: 1, productId: 1, productName: 'A', quantity: 3, unitPrice: 10, total: 30, createdAt: now),
      SaleItem(saleId: 2, productId: 2, productName: 'B', quantity: 1, unitPrice: 100, total: 100, createdAt: now),
    ];
    final top = topProductsByQuantity(items);
    expect(top.first.productKey, '1');
    expect(top.first.quantity, 5);
    final byRevenue = topProductsByRevenue(items);
    expect(byRevenue.first.productKey, '2');
  });

  test('analyzeStock classifies out and low stock', () {
    final alerts = analyzeStock([
      product(1, stock: 0, minStock: 5),
      product(2, stock: 3, minStock: 5),
      product(3, stock: 20, minStock: 5),
    ]);
    expect(alerts.length, 2);
    expect(alerts.first.level, StockAlertLevel.out);
    expect(alerts.last.level, StockAlertLevel.low);
  });

  test('buildReorderPlan suggests quantities from sales velocity', () {
    final plan = buildReorderPlan(
      products: [product(1, stock: 2, minStock: 5)],
      saleItems: [
        SaleItem(saleId: 1, productId: 1, productName: 'P1', quantity: 30, unitPrice: 10, total: 300, createdAt: now),
      ],
      windowDays: 30,
      coverDays: 14,
    );
    expect(plan.length, 1);
    expect(plan.first.avgDailySales, 1);
    expect(plan.first.suggestedQuantity, 17); // 5 + 14 - 2
  });

  test('subscribersDueSoon returns overdue and expiring sorted', () {
    final due = subscribersDueSoon([
      subscriber(1, end: DateTime(2026, 3, 20)),
      subscriber(2, end: DateTime(2026, 3, 10)),
      subscriber(3, end: DateTime(2026, 5, 1)),
    ], withinDays: 7, now: now);
    expect(due.length, 2);
    expect(due.first.subscriber.id, 2);
    expect(due.first.isOverdue, isTrue);
  });

  test('renewalRiskScore grows near expiry and with debt', () {
    final low = subscriber(1, end: DateTime(2026, 4, 30));
    final high = subscriber(2, end: DateTime(2026, 3, 15), debts: 150);
    expect(renewalRiskScore(high, now: now), greaterThan(renewalRiskScore(low, now: now)));
    expect(renewalRiskScore(high, now: now), lessThanOrEqualTo(100));
  });

  test('rankDebtRisk orders by score', () {
    final ranked = rankDebtRisk([
      subscriber(1, debts: 10, lastPay: now),
      subscriber(2, debts: 500, lastPay: DateTime(2025, 12, 1)),
    ], now: now);
    expect(ranked.first.subscriber.id, 2);
  });

  test('buildInsights detects sales growth and stock alerts', () {
    final insights = buildInsights(
      sales: [sale(200, DateTime(2026, 3, 1)), sale(100, DateTime(2026, 2, 1))],
      products: [product(1, stock: 0, minStock: 3)],
      subscribers: const <Subscriber>[],
      now: now,
    );
    expect(insights.any((i) => i.type == InsightType.salesUp), isTrue);
    expect(insights.any((i) => i.type == InsightType.outOfStock), isTrue);
  });

  test('buildReportSummary aggregates sales', () {
    final summary = buildReportSummary([
      sale(100, DateTime(2026, 3, 1)),
      sale(300, DateTime(2026, 3, 2)),
    ]);
    expect(summary.salesCount, 2);
    expect(summary.revenue, 400);
    expect(summary.averageSale, 200);
    expect(summary.maxSale, 300);
  });
}
