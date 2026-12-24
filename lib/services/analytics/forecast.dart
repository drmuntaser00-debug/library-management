import '../../models/models.dart';
import 'money_math.dart';

/// توقع طلب لمنتج: متوسط البيع اليومي، اتجاه النمو، الكمية المقترحة.
class DemandForecast {
  const DemandForecast({
    required this.product,
    required this.avgDailyRecent,
    required this.avgDailyPrevious,
    required this.forecastQuantity,
    required this.suggestedQuantity,
    required this.daysOfCover,
  });

  final Product product;
  final double avgDailyRecent;
  final double avgDailyPrevious;
  final double forecastQuantity;
  final double suggestedQuantity;
  final double daysOfCover;

  /// اتجاه الطلب: موجب = الطلب يزيد.
  double get trendRatio {
    if (avgDailyPrevious <= 0) return avgDailyRecent > 0 ? 1 : 0;
    return (avgDailyRecent - avgDailyPrevious) / avgDailyPrevious;
  }
}

/// توقع الطلب من تاريخ الفواتير: متوسط آخر نصف المدة مقابل النصف السابق
/// (اتجاه) ثم كمية تغطي [coverDays] يوماً فوق الحد الأدنى للمخزون.
List<DemandForecast> buildDemandForecast({
  required List<Product> products,
  required List<SaleItem> items,
  List<Sale> sales = const <Sale>[],
  int historyDays = 60,
  int coverDays = 14,
  DateTime? now,
}) {
  final reference = now ?? DateTime.now();
  final safeHistory = historyDays < 2 ? 2 : historyDays;
  final half = safeHistory ~/ 2;
  final recentStart = reference.subtract(Duration(days: half));
  final previousStart = reference.subtract(Duration(days: safeHistory));

  final saleDateById = <int, DateTime>{
    for (final sale in sales)
      if (sale.id != null && sale.deletedAt == null && sale.status == 'completed')
        sale.id!: sale.saleDate,
  };

  final recentQty = <int, double>{};
  final previousQty = <int, double>{};
  for (final item in items) {
    final productId = item.productId;
    if (productId == null) continue;
    DateTime date = item.createdAt;
    if (saleDateById.isNotEmpty) {
      final fromSale = saleDateById[item.saleId];
      if (fromSale == null && sales.isNotEmpty) continue; // فاتورة غير مكتملة/ملغاة
      if (fromSale != null) date = fromSale;
    }
    if (date.isBefore(previousStart) || date.isAfter(reference)) continue;
    if (date.isAfter(recentStart)) {
      recentQty[productId] = (recentQty[productId] ?? 0) + item.quantity;
    } else {
      previousQty[productId] = (previousQty[productId] ?? 0) + item.quantity;
    }
  }

  final forecasts = <DemandForecast>[];
  for (final product in products) {
    final id = product.id;
    if (id == null) continue;
    final recent = recentQty[id] ?? 0;
    final previous = previousQty[id] ?? 0;
    final avgRecent = round2(recent / half);
    final avgPrevious = round2(previous / half);
    final trendPerDay = (avgRecent - avgPrevious) / half;
    final projected = avgRecent + trendPerDay * (coverDays / 2);
    final forecast = round2(projected < 0 ? 0 : projected * coverDays);
    final target = forecast + product.minStock;
    final suggested = round2(target - product.stock);
    final daysOfCover = avgRecent <= 0 ? double.infinity : round2(product.stock / avgRecent);
    forecasts.add(
      DemandForecast(
        product: product,
        avgDailyRecent: avgRecent,
        avgDailyPrevious: avgPrevious,
        forecastQuantity: forecast,
        suggestedQuantity: suggested <= 0 ? 0 : suggested,
        daysOfCover: daysOfCover,
      ),
    );
  }

  forecasts.sort((a, b) {
    final aInf = a.daysOfCover.isInfinite ? 999999.0 : a.daysOfCover;
    final bInf = b.daysOfCover.isInfinite ? 999999.0 : b.daysOfCover;
    return aInf.compareTo(bInf);
  });
  return forecasts;
}

/// الطلبات المقترحة فقط (كمية > 0).
List<DemandForecast> restockSuggestions(List<DemandForecast> forecasts, {int limit = 20}) =>
    forecasts.where((f) => f.suggestedQuantity > 0).take(limit).toList();
