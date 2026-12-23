import '../../models/models.dart';

class ProductSalesSummary {
  const ProductSalesSummary({
    required this.productKey,
    required this.name,
    required this.quantity,
    required this.revenue,
  });

  final String productKey;
  final String name;
  final double quantity;
  final double revenue;
}

/// الأكثر مبيعاً من بنود الفواتير — مرتبة حسب الكمية ثم الإيراد.
List<ProductSalesSummary> topProductsByQuantity(
  List<SaleItem> items, {
  int limit = 5,
}) {
  final map = <String, ProductSalesSummary>{};
  for (final item in items) {
    final key = item.productId?.toString() ?? item.productName;
    final existing = map[key];
    map[key] = ProductSalesSummary(
      productKey: key,
      name: item.productName,
      quantity: (existing?.quantity ?? 0) + item.quantity,
      revenue: (existing?.revenue ?? 0) + item.total,
    );
  }
  final list = map.values.toList()
    ..sort((a, b) {
      final byQty = b.quantity.compareTo(a.quantity);
      if (byQty != 0) return byQty;
      return b.revenue.compareTo(a.revenue);
    });
  return list.take(limit).toList();
}

/// الأكثر إيراداً.
List<ProductSalesSummary> topProductsByRevenue(
  List<SaleItem> items, {
  int limit = 5,
}) {
  final list = topProductsByQuantity(items, limit: items.length)
    ..sort((a, b) => b.revenue.compareTo(a.revenue));
  return list.take(limit).toList();
}
