import '../../models/models.dart';
import '../analytics/money_math.dart';
import '../../l10n/ui_strings.dart';

/// محطة طباعة الطلب (مطبخ/بار/شواية...).
enum KitchenStation { kitchen, grill, drinks, dessert, other }

Map<KitchenStation, String> get stationLabelsAr => <KitchenStation, String>{
  KitchenStation.kitchen: tr('station_kitchen'),
  KitchenStation.grill: tr('station_grill'),
  KitchenStation.drinks: tr('station_drinks'),
  KitchenStation.dessert: tr('station_dessert'),
  KitchenStation.other: tr('station_other'),
};

/// مكوّن في وصفة: منتج خام بكمية لكل وحدة مباعة.
class RecipeIngredient {
  const RecipeIngredient({
    required this.ingredientProductId,
    required this.quantityPerUnit,
  });

  final int ingredientProductId;
  final double quantityPerUnit;
}

/// وصفة صنف (منتج مركب): مكوّنات ومحطة تحضير.
class Recipe {
  const Recipe({
    required this.productId,
    required this.ingredients,
    this.station = KitchenStation.kitchen,
    this.yieldQuantity = 1,
  });

  final int productId;
  final List<RecipeIngredient> ingredients;
  final KitchenStation station;
  final double yieldQuantity;
}

/// حزمة (bundle): مجموعة منتجات تُباع كوحدة واحدة بسعر خاص.
class ProductBundle {
  const ProductBundle({
    required this.id,
    required this.name,
    required this.components,
    required this.bundlePrice,
  });

  final int id;
  final String name;
  final List<BundleComponent> components;
  final double bundlePrice;
}

class BundleComponent {
  const BundleComponent({required this.productId, required this.quantity});

  final int productId;
  final double quantity;
}

/// بند لازم للخصم من المخزون بعد البيع.
class StockConsumption {
  const StockConsumption({
    required this.productId,
    required this.quantity,
    required this.reason,
    this.station = KitchenStation.kitchen,
  });

  final int productId;
  final double quantity;
  final String reason;
  final KitchenStation station;
}

/// يوسّع الحزم إلى مكوّناتها قبل البيع (الحزمة لا تخنق مخزوناً بنفسها).
List<StockConsumption> expandBundles({
  required List<SaleItemDraft> items,
  required List<ProductBundle> bundles,
}) {
  final byId = <int, ProductBundle>{for (final bundle in bundles) bundle.id: bundle};
  final out = <StockConsumption>[];
  for (final item in items) {
    final bundle = byId[item.productId];
    if (bundle == null) {
      out.add(
        StockConsumption(
          productId: item.productId,
          quantity: item.quantity,
          reason: 'sale',
        ),
      );
      continue;
    }
    for (final component in bundle.components) {
      out.add(
        StockConsumption(
          productId: component.productId,
          quantity: round2(component.quantity * item.quantity),
          reason: 'bundle:${bundle.id}',
        ),
      );
    }
  }
  return out;
}

/// خصم المكوّنات من المخزون حسب الوصفات (وصفة لكل وحدة مباعة).
List<StockConsumption> recipeConsumptions({
  required List<SaleItemDraft> items,
  required List<Recipe> recipes,
}) {
  final byProduct = <int, Recipe>{for (final recipe in recipes) recipe.productId: recipe};
  final out = <StockConsumption>[];
  for (final item in items) {
    final recipe = byProduct[item.productId];
    if (recipe == null) continue;
    final units = recipe.yieldQuantity <= 0 ? item.quantity : item.quantity / recipe.yieldQuantity;
    for (final ingredient in recipe.ingredients) {
      out.add(
        StockConsumption(
          productId: ingredient.ingredientProductId,
          quantity: round2(ingredient.quantityPerUnit * units),
          reason: 'recipe:${recipe.productId}',
          station: recipe.station,
        ),
      );
    }
  }
  return out;
}

/// تجميع الاستهلاك المكرر لنفس المنتج في بند واحد.
List<StockConsumption> mergeConsumptions(List<StockConsumption> items) {
  final map = <int, StockConsumption>{};
  for (final item in items) {
    final existing = map[item.productId];
    if (existing == null) {
      map[item.productId] = item;
    } else {
      map[item.productId] = StockConsumption(
        productId: item.productId,
        quantity: round2(existing.quantity + item.quantity),
        reason: existing.reason,
        station: existing.station,
      );
    }
  }
  return map.values.toList();
}

/// هل يكفي المخزون لكل الاستهلاك؟ يرجع المنتجات الناقصة بأسمائها.
List<String> insufficientStock({
  required List<StockConsumption> consumptions,
  required Map<int, double> stockByProduct,
  required Map<int, String> nameByProduct,
}) {
  final needed = <int, double>{};
  for (final item in consumptions) {
    needed[item.productId] = (needed[item.productId] ?? 0) + item.quantity;
  }
  final missing = <String>[];
  needed.forEach((productId, quantity) {
    final available = stockByProduct[productId] ?? 0;
    if (available + 0.0001 < quantity) {
      missing.add(nameByProduct[productId] ?? '#$productId');
    }
  });
  return missing;
}

/// تقسيم بنود الطلب على المحطات لطباعة تذاكر منفصلة (شواية/بار/مطبخ).
Map<KitchenStation, List<SaleItemDraft>> ticketsByStation({
  required List<SaleItemDraft> items,
  required List<Recipe> recipes,
}) {
  final byProduct = <int, Recipe>{for (final recipe in recipes) recipe.productId: recipe};
  final map = <KitchenStation, List<SaleItemDraft>>{};
  for (final item in items) {
    final station = byProduct[item.productId]?.station ?? KitchenStation.kitchen;
    map.putIfAbsent(station, () => <SaleItemDraft>[]).add(item);
  }
  return map;
}

/// سعر الحزمة مقابل مجموع مكوناتها (لتظهر الوفر للزبون).
double bundleSaving(ProductBundle bundle, Map<int, double> priceByProduct) {
  var parts = 0.0;
  for (final component in bundle.components) {
    parts += (priceByProduct[component.productId] ?? 0) * component.quantity;
  }
  return round2(parts - bundle.bundlePrice);
}
