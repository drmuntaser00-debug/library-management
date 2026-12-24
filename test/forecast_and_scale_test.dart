import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/models/models.dart';
import 'package:library_management/services/analytics/forecast.dart';
import 'package:library_management/services/scale/weight_scale.dart';

Product _product(int id, {double stock = 0, double minStock = 0, String unit = 'قطعة'}) => Product(
      id: id,
      name: 'P$id',
      stock: stock,
      minStock: minStock,
      buyPrice: 5,
      sellPrice: 10,
      unit: unit,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

SaleItem _item(int productId, double qty, DateTime at, {int saleId = 1}) => SaleItem(
      saleId: saleId,
      productId: productId,
      productName: 'P$productId',
      quantity: qty,
      unitPrice: 10,
      total: qty * 10,
      createdAt: at,
    );

Sale _sale(int id, DateTime date) => Sale(
      id: id,
      invoiceNumber: 'INV-$id',
      saleDate: date,
      createdAt: date,
      updatedAt: date,
    );

void main() {
  final now = DateTime(2026, 6, 30);

  group('demand forecast', () {
    test('recent sales drive the suggested quantity and days of cover', () {
      final sales = <Sale>[for (var i = 0; i < 30; i++) _sale(i + 1, now.subtract(Duration(days: i)))];
      final items = <SaleItem>[
        for (var i = 0; i < 30; i++) _item(1, 2, now.subtract(Duration(days: i)), saleId: i + 1),
      ];
      final forecast = buildDemandForecast(
        products: <Product>[_product(1, stock: 5, minStock: 5)],
        items: items,
        sales: sales,
        historyDays: 30,
        coverDays: 14,
        now: now,
      );
      final row = forecast.first;
      expect(row.avgDailyRecent, closeTo(2, 0.6));
      expect(row.suggestedQuantity, greaterThan(0));
      expect(row.daysOfCover, lessThan(10));
    });

    test('excludes items from cancelled or incomplete sales', () {
      final completed = Sale(
        id: 1,
        invoiceNumber: 'INV-1',
        saleDate: now,
        createdAt: now,
        updatedAt: now,
      );
      final cancelled = Sale(
        id: 2,
        invoiceNumber: 'INV-2',
        status: 'cancelled',
        saleDate: now,
        createdAt: now,
        updatedAt: now,
      );
      final forecast = buildDemandForecast(
        products: <Product>[_product(1, stock: 0)],
        items: <SaleItem>[
          _item(1, 5, now, saleId: 1),
          _item(1, 100, now, saleId: 2),
        ],
        sales: <Sale>[completed, cancelled],
        historyDays: 30,
        coverDays: 10,
        now: now,
      );
      expect(forecast.first.avgDailyRecent, lessThan(1));
    });

    test('restock suggestions skip products with enough stock', () {
      final forecast = buildDemandForecast(
        products: <Product>[_product(1, stock: 500, minStock: 5)],
        items: <SaleItem>[_item(1, 2, now, saleId: 1)],
        sales: <Sale>[_sale(1, now)],
        now: now,
      );
      expect(restockSuggestions(forecast), isEmpty);
    });
  });

  group('scale barcodes', () {
    test('13-digit EAN starting with 2 carries PLU and weight in grams', () {
      final reading = BarcodeScaleParser.parse('2123450075008');
      expect(reading, isNotNull);
      expect(reading!.plu, '12345');
      expect(reading.weightKg, closeTo(0.75, 0.001));
    });

    test('manual PLU*weight form is accepted', () {
      final reading = BarcodeScaleParser.parse('778*1.25');
      expect(reading!.plu, '778');
      expect(reading.weightKg, closeTo(1.25, 0.001));
    });

    test('normal product barcodes are not treated as weight barcodes', () {
      expect(BarcodeScaleParser.parse('6221031945531'), isNull);
      expect(BarcodeScaleParser.parse(''), isNull);
    });

    test('weighted units are detected, pieces are not', () {
      expect(isWeightedUnit('كجم'), isTrue);
      expect(isWeightedUnit('لتر'), isTrue);
      expect(isWeightedUnit('kg'), isTrue);
      expect(isWeightedUnit('قطعة'), isFalse);
      expect(allowsDecimalQuantity(_product(1, unit: 'كجم')), isTrue);
      expect(allowsDecimalQuantity(_product(2)), isFalse);
    });
  });
}
