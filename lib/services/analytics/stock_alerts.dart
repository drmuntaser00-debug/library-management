import '../../models/models.dart';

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
