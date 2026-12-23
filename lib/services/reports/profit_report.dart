import '../../models/models.dart';

/// ربح منتج أو تصنيف: الإيراد ناقص تكلفة الشراء للكميات المبيعة.
class ProfitLine {
  const ProfitLine({
    required this.key,
    required this.name,
    required this.quantity,
    required this.revenue,
    required this.cost,
  });

  final String key;
  final String name;
  final double quantity;
  final double revenue;
  final double cost;

  double get profit => revenue - cost;
  double get margin => revenue > 0 ? (profit / revenue) * 100 : 0.0;
}

/// تقرير الربحية على مستوى المنتج والتصنيف.
class ProfitReport {
  const ProfitReport({
    required this.byProduct,
    required this.byCategory,
    required this.totalRevenue,
    required this.totalCost,
  });

  final List<ProfitLine> byProduct;
  final List<ProfitLine> byCategory;
  final double totalRevenue;
  final double totalCost;

  double get totalProfit => totalRevenue - totalCost;
  double get margin => totalRevenue > 0 ? (totalProfit / totalRevenue) * 100 : 0.0;
}

/// حساب الربح لكل منتج وتصنيف من بنود الفواتير مع تكلفة الشراء من المنتجات.
ProfitReport buildProfitReport({
  required List<SaleItem> items,
  required List<Product> products,
}) {
  final productById = <int, Product>{};
  for (final product in products) {
    if (product.id != null) productById[product.id!] = product;
  }

  final byProductMap = <String, _Acc>{};
  final byCategoryMap = <String, _Acc>{};
  var totalRevenue = 0.0;
  var totalCost = 0.0;

  for (final item in items) {
    final product = item.productId == null ? null : productById[item.productId];
    final unitCost = product?.buyPrice ?? 0.0;
    final cost = unitCost * item.quantity;
    final key = item.productId?.toString() ?? item.productName;
    final name = product?.name ?? item.productName;
    final categoryName = (product?.category ?? '').trim().isEmpty ? '-' : product!.category!.trim();

    final productAcc = byProductMap.putIfAbsent(key, () => _Acc(name));
    productAcc.add(item.quantity, item.total, cost);

    final categoryAcc = byCategoryMap.putIfAbsent(categoryName, () => _Acc(categoryName));
    categoryAcc.add(item.quantity, item.total, cost);

    totalRevenue += item.total;
    totalCost += cost;
  }

  List<ProfitLine> toLines(Map<String, _Acc> map) {
    final lines = <ProfitLine>[
      for (final entry in map.entries)
        ProfitLine(
          key: entry.key,
          name: entry.value.name,
          quantity: entry.value.quantity,
          revenue: entry.value.revenue,
          cost: entry.value.cost,
        ),
    ];
    lines.sort((a, b) => b.profit.compareTo(a.profit));
    return lines;
  }

  return ProfitReport(
    byProduct: toLines(byProductMap),
    byCategory: toLines(byCategoryMap),
    totalRevenue: totalRevenue,
    totalCost: totalCost,
  );
}

class _Acc {
  _Acc(this.name);
  final String name;
  double quantity = 0;
  double revenue = 0;
  double cost = 0;

  void add(double qty, double rev, double costValue) {
    quantity += qty;
    revenue += rev;
    cost += costValue;
  }
}
