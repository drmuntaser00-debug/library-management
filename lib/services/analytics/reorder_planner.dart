import '../../models/models.dart';

class ReorderSuggestion {
  const ReorderSuggestion({
    required this.product,
    required this.avgDailySales,
    required this.daysOfCover,
    required this.suggestedQuantity,
  });

  final Product product;
  final double avgDailySales;
  final double daysOfCover;
  final double suggestedQuantity;
}

/// خطة إعادة طلب: متوسط البيع اليومي من بنود الفواتير ثم كمية تغطي [coverDays] يوماً
/// فوق الحد الأدنى للمخزون.
List<ReorderSuggestion> buildReorderPlan({
  required List<Product> products,
  required List<SaleItem> saleItems,
  int windowDays = 30,
  int coverDays = 14,
  int minHistoryQuantity = 1,
}) {
  final window = windowDays <= 0 ? 1 : windowDays;
  final soldByProduct = <int, double>{};
  for (final item in saleItems) {
    final id = item.productId;
    if (id == null) continue;
    soldByProduct[id] = (soldByProduct[id] ?? 0) + item.quantity;
  }

  final suggestions = <ReorderSuggestion>[];
  for (final product in products) {
    final id = product.id;
    if (id == null) continue;
    final sold = soldByProduct[id] ?? 0;
    if (sold < minHistoryQuantity && product.stock > product.minStock) continue;
    final avgDaily = sold / window;
    final target = product.minStock + avgDaily * coverDays;
    final suggested = target - product.stock;
    if (suggested <= 0) continue;
    suggestions.add(
      ReorderSuggestion(
        product: product,
        avgDailySales: avgDaily,
        daysOfCover: avgDaily <= 0 ? double.infinity : product.stock / avgDaily,
        suggestedQuantity: suggested.ceilToDouble(),
      ),
    );
  }
  suggestions.sort((a, b) {
    final aInf = a.daysOfCover.isInfinite ? 9999.0 : a.daysOfCover;
    final bInf = b.daysOfCover.isInfinite ? 9999.0 : b.daysOfCover;
    return aInf.compareTo(bInf);
  });
  return suggestions;
}

double estimateReorderCost(List<ReorderSuggestion> suggestions) {
  var total = 0.0;
  for (final s in suggestions) {
    total += s.suggestedQuantity * s.product.buyPrice;
  }
  return total;
}
