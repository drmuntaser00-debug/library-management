import '../../models/models.dart';

/// سطر تقييم مخزون لمنتج: الكمية × متوسط تكلفة الشراء.
class InventoryValuationRow {
  const InventoryValuationRow({
    required this.product,
    required this.quantity,
    required this.unitCost,
  });

  final Product product;
  final double quantity;
  final double unitCost;

  double get totalCost => quantity * unitCost;
  double get potentialRevenue => quantity * product.sellPrice;
  double get potentialProfit => potentialRevenue - totalCost;
}

/// تقييم المخزون الحالي كله مرتباً من الأعلى قيمة للأقل.
class InventoryValuation {
  const InventoryValuation({required this.rows, required this.totalCost});

  final List<InventoryValuationRow> rows;
  final double totalCost;

  double get totalPotentialRevenue {
    var total = 0.0;
    for (final row in rows) {
      total += row.potentialRevenue;
    }
    return total;
  }

  double get totalPotentialProfit => totalPotentialRevenue - totalCost;
}

InventoryValuation buildInventoryValuation(List<Product> products, {bool includeZero = false}) {
  final rows = <InventoryValuationRow>[];
  for (final product in products) {
    if (!includeZero && product.stock <= 0) continue;
    rows.add(
      InventoryValuationRow(
        product: product,
        quantity: product.stock,
        unitCost: product.buyPrice,
      ),
    );
  }
  rows.sort((a, b) => b.totalCost.compareTo(a.totalCost));
  var total = 0.0;
  for (final row in rows) {
    total += row.totalCost;
  }
  return InventoryValuation(rows: rows, totalCost: total);
}
