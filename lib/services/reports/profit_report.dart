import '../../models/models.dart';
import '../analytics/money_math.dart';

/// ربح منتج أو تصنيف: الإيراد الصافي (بعد توزيع الخصم) ناقص تكلفة الشراء.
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
/// عند تمرير [sales] يُوزَّع خصم كل فاتورة على بنودها تناسبياً وتُستبعد
/// الفواتير غير المكتملة والملغاة (الضريبة ليست إيراداً ولا تُدرج في الإيراد).
ProfitReport buildProfitReport({
  required List<SaleItem> items,
  required List<Product> products,
  List<Sale>? sales,
}) {
  final productById = <int, Product>{};
  for (final product in products) {
    if (product.id != null) productById[product.id!] = product;
  }
  final saleById = <int, Sale>{};
  if (sales != null) {
    for (final sale in sales) {
      if (sale.id != null) saleById[sale.id!] = sale;
    }
  }

  final byProductMap = <String, _Acc>{};
  final byCategoryMap = <String, _Acc>{};
  var totalRevenue = 0.0;
  var totalCost = 0.0;

  for (final item in items) {
    Sale? sale;
    if (sales != null) {
      sale = saleById[item.saleId];
      if (sale != null && (sale.deletedAt != null || sale.status != 'completed')) {
        continue;
      }
    }
    final product = item.productId == null ? null : productById[item.productId];
    final unitCost = product?.buyPrice ?? 0.0;
    final cost = round2(unitCost * item.quantity);
    var netRevenue = item.total;
    if (sale != null && sale.subtotal > 0 && sale.discount > 0) {
      final share = sale.discount * (item.total / sale.subtotal);
      netRevenue = round2(item.total - share);
      if (netRevenue < 0) netRevenue = 0;
    }
    final key = item.productId?.toString() ?? item.productName;
    final name = product?.name ?? item.productName;
    final categoryName =
        (product?.category ?? '').trim().isEmpty ? '-' : product!.category!.trim();

    final productAcc = byProductMap.putIfAbsent(key, () => _Acc(name));
    productAcc.add(item.quantity, netRevenue, cost);

    final categoryAcc = byCategoryMap.putIfAbsent(categoryName, () => _Acc(categoryName));
    categoryAcc.add(item.quantity, netRevenue, cost);

    totalRevenue += netRevenue;
    totalCost += cost;
  }

  List<ProfitLine> toLines(Map<String, _Acc> map) {
    final lines = <ProfitLine>[
      for (final entry in map.entries)
        ProfitLine(
          key: entry.key,
          name: entry.value.name,
          quantity: entry.value.quantity,
          revenue: round2(entry.value.revenue),
          cost: round2(entry.value.cost),
        ),
    ];
    lines.sort((a, b) => b.profit.compareTo(a.profit));
    return lines;
  }

  return ProfitReport(
    byProduct: toLines(byProductMap),
    byCategory: toLines(byCategoryMap),
    totalRevenue: round2(totalRevenue),
    totalCost: round2(totalCost),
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
