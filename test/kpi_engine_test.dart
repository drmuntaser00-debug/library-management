import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/domain/kpi/kpi_catalog.dart';
import 'package:library_management/services/analytics/kpi_engine.dart';

KpiPeriodData _month({
  double revenue = 0,
  double cogs = 0,
  int sales = 0,
  double items = 0,
  double expenses = 0,
  double? labor,
  double? rent,
  double? previous,
  double? shrink,
  double? inventory,
  int? membersAtStart,
  int? membersLost,
}) =>
    KpiPeriodData(
      start: DateTime(2026, 11, 1),
      end: DateTime(2026, 12, 1),
      revenue: revenue,
      cogs: cogs,
      salesCount: sales,
      itemsSold: items,
      totalExpenses: expenses,
      laborCost: labor,
      rentCost: rent,
      previousRevenue: previous,
      shrinkValue: shrink,
      inventoryValue: inventory,
      membersAtStart: membersAtStart,
      membersLost: membersLost,
    );

KpiResult _find(KpiHealth h, String id) => h.results.firstWhere((r) => r.kpi.id == id);

void main() {
  test('restaurant: food cost, labor and prime cost against the reference ranges', () {
    final health = evaluateKpis(
      businessType: 'restaurant',
      periods: <KpiPeriodData>[
        _month(revenue: 100000, cogs: 40000, sales: 500, items: 900, expenses: 45000, labor: 30000, rent: 10000, previous: 90000),
      ],
    );
    final food = _find(health, 'cost_of_goods_pct');
    expect(food.value, closeTo(40, 0.001));
    expect(food.status, KpiStatus.aboveMax);
    expect(_find(health, 'labor_pct').status, KpiStatus.inRange);
    expect(_find(health, 'prime_cost_pct').value, closeTo(70, 0.001));
    expect(_find(health, 'prime_cost_pct').status, KpiStatus.aboveMax);
    expect(_find(health, 'rent_pct').status, KpiStatus.inRange);
    expect(_find(health, 'sales_growth').value, closeTo(11.11, 0.01));
    expect(_find(health, 'avg_ticket').value, 200);
    // صافي: 100000 − 40000 − 45000 = 15%، فوق مدى 3–9% المرجعي.
    expect(_find(health, 'net_margin').status, KpiStatus.aboveMax);
    // خارج المدى أولاً في الترتيب.
    expect(health.results.first.isOut, isTrue);
    // مؤشرات السوبرماركت ما تظهرش للمطعم.
    expect(health.results.any((r) => r.kpi.id == 'inventory_turnover'), isFalse);
  });

  test('break-even: expenses over contribution margin', () {
    final d = _month(revenue: 50000, cogs: 20000, expenses: 60000);
    // هامش المساهمة 60%، فالتعادل 100000 والتغطية 50%.
    expect(breakEvenSales(d), closeTo(100000, 0.01));
    final health = evaluateKpis(businessType: 'cafe-unknown', periods: <KpiPeriodData>[d]);
    final cover = _find(health, 'break_even_cover');
    expect(cover.value, closeTo(50, 0.01));
    expect(cover.status, KpiStatus.belowMin);
    expect(cover.detail, closeTo(100000, 0.01));
  });

  test('missing data is reported as no data, not as zero', () {
    final health = evaluateKpis(businessType: 'supermarket', periods: <KpiPeriodData>[_month()]);
    expect(_find(health, 'gross_margin').status, KpiStatus.noData);
    expect(_find(health, 'labor_pct').status, KpiStatus.noData);
    expect(_find(health, 'shrink_pct').status, KpiStatus.noData);
    expect(health.score, isNull);
  });

  test('supermarket shrink and turnover; gym churn', () {
    final market = evaluateKpis(
      businessType: 'supermarket',
      periods: <KpiPeriodData>[_month(revenue: 300000, cogs: 220000, shrink: 15000, inventory: 200000)],
    );
    expect(_find(market, 'shrink_pct').value, closeTo(5, 0.001));
    expect(_find(market, 'shrink_pct').status, KpiStatus.aboveMax);
    // 220000 في 30 يوم ≈ 2.68 مليون في السنة ÷ 200000 ≈ 13.4 مرة، تحت 16.
    expect(_find(market, 'inventory_turnover').status, KpiStatus.belowMin);

    final gym = evaluateKpis(
      businessType: 'gym',
      periods: <KpiPeriodData>[_month(revenue: 50000, membersAtStart: 200, membersLost: 6)],
    );
    expect(_find(gym, 'member_churn').value, closeTo(3, 0.001));
    expect(_find(gym, 'member_churn').status, KpiStatus.inRange);
  });

  test('shop ranges override the reference and round-trip through settings', () {
    final custom = KpiRanges.empty.withRange('cost_of_goods_pct', const KpiRange(min: 30, max: 45));
    final decoded = KpiRanges.decode(custom.encode());
    final health = evaluateKpis(
      businessType: 'restaurant',
      periods: <KpiPeriodData>[_month(revenue: 100000, cogs: 40000)],
      ranges: decoded,
    );
    final food = _find(health, 'cost_of_goods_pct');
    expect(food.status, KpiStatus.inRange);
    expect(food.isCustomRange, isTrue);
    expect(decoded.withRange('cost_of_goods_pct', null).isCustom(KpiCatalog.costOfGoods), isFalse);
    expect(KpiRanges.decode('not json').overrides, isEmpty);
  });

  test('history follows the periods, oldest first', () {
    final health = evaluateKpis(
      businessType: 'retail',
      periods: <KpiPeriodData>[
        _month(revenue: 1000, cogs: 700),
        _month(revenue: 2000, cogs: 1200),
      ],
    );
    final gm = _find(health, 'gross_margin');
    expect(gm.history.length, 2);
    expect(gm.history.first, closeTo(30, 0.001));
    expect(gm.value, closeTo(40, 0.001));
  });
}
