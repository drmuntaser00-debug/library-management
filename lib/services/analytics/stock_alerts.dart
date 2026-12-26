import '../../models/models.dart';
import 'money_math.dart';

enum StockAlertLevel { out, low, ok }

class StockAlert {
  const StockAlert({
    required this.product,
    required this.level,
    required this.deficit,
  });

  final Product product;
  final StockAlertLevel level;
  final double deficit;
}

/// تحليل مخزون كل المنتجات وتحديد الناقص منها.
List<StockAlert> analyzeStock(List<Product> products) {
  final alerts = <StockAlert>[];
  for (final product in products) {
    if (!product.tracksStock) continue;
    if (product.stock <= 0) {
      alerts.add(
        StockAlert(
          product: product,
          level: StockAlertLevel.out,
          deficit: product.minStock > 0 ? product.minStock : 1,
        ),
      );
    } else if (product.minStock > 0 && product.stock <= product.minStock) {
      alerts.add(
        StockAlert(
          product: product,
          level: StockAlertLevel.low,
          deficit: product.minStock - product.stock,
        ),
      );
    }
  }
  alerts.sort((a, b) {
    final rank = _levelRank(b.level).compareTo(_levelRank(a.level));
    if (rank != 0) return rank;
    return a.product.stock.compareTo(b.product.stock);
  });
  return alerts;
}

int _levelRank(StockAlertLevel level) {
  switch (level) {
    case StockAlertLevel.out:
      return 2;
    case StockAlertLevel.low:
      return 1;
    case StockAlertLevel.ok:
      return 0;
  }
}

int countStockLevel(List<Product> products, StockAlertLevel level) =>
    analyzeStock(products).where((a) => a.level == level).length;

int _urgencyRank(Product product) {
  if (product.stock <= 0) return 2;
  if (product.minStock > 0 && product.stock <= product.minStock) return 1;
  return 0;
}

/// ترتيب المنتجات حسب الاستعجال لشاشة المخزون:
/// النافد أولاً ثم الناقص (الأكبر عجزاً أولاً) ثم باقي المنتجات (الأقل رصيداً
/// أولاً)، وفي كل مجموعة ترتيب أبجدي بالاسم.
List<Product> sortProductsByUrgency(List<Product> products) {
  final ranked = List<Product>.from(products);
  ranked.sort((a, b) {
    final byRank = _urgencyRank(b).compareTo(_urgencyRank(a));
    if (byRank != 0) return byRank;
    final rank = _urgencyRank(a);
    if (rank == 2) {
      final deficitA = a.minStock > 0 ? a.minStock : 1;
      final deficitB = b.minStock > 0 ? b.minStock : 1;
      final byDeficit = deficitB.compareTo(deficitA);
      if (byDeficit != 0) return byDeficit;
    } else if (rank == 1) {
      final deficitA = a.minStock - a.stock;
      final deficitB = b.minStock - b.stock;
      final byDeficit = deficitB.compareTo(deficitA);
      if (byDeficit != 0) return byDeficit;
    } else {
      final byStock = a.stock.compareTo(b.stock);
      if (byStock != 0) return byStock;
    }
    return a.name.compareTo(b.name);
  });
  return ranked;
}

/// قيمة المخزون بالتكلفة (الرصيد × سعر الشراء) لكل المنتجات ذات الرصيد.
double inventoryValueAtCost(Iterable<Product> products) {
  var total = 0.0;
  for (final product in products) {
    if (product.stock > 0 && product.buyPrice > 0) {
      total += product.stock * product.buyPrice;
    }
  }
  return round2(total);
}
