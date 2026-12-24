import '../../models/models.dart';
import '../analytics/money_math.dart';

class InventoryValuationRow {
  const InventoryValuationRow({
    required this.product,
    required this.quantity,
    required this.unitCost,
  });

  final Product product;
  final double quantity;
  final double unitCost;

  double get totalCost => round2(quantity * unitCost);
  double get potentialRevenue => round2(quantity * product.sellPrice);
  double get potentialProfit => round2(potentialRevenue - totalCost);
}

class InventoryValuation {
  const InventoryValuation({required this.rows, required this.totalCost});

  final List<InventoryValuationRow> rows;
  final double totalCost;

  double get totalPotentialRevenue {
    var total = 0.0;
    for (final row in rows) {
      total += row.potentialRevenue;
    }
    return round2(total);
  }

  double get totalPotentialProfit => round2(totalPotentialRevenue - totalCost);
}

InventoryValuation buildInventoryValuation(List<Product> products, {bool includeZero = false}) {
  final rows = <InventoryValuationRow>[];
  for (final product in products) {
    if (product.stock <= 0) {
      if (includeZero) {
        rows.add(InventoryValuationRow(product: product, quantity: 0, unitCost: product.buyPrice));
      }
      continue;
    }
    rows.add(InventoryValuationRow(product: product, quantity: product.stock, unitCost: product.buyPrice));
  }
  rows.sort((a, b) => b.totalCost.compareTo(a.totalCost));
  var total = 0.0;
  for (final row in rows) {
    total += row.totalCost;
  }
  return InventoryValuation(rows: rows, totalCost: round2(total));
}
