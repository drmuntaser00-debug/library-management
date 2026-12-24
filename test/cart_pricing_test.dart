import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/models/models.dart';
import 'package:library_management/services/analytics/cart_pricing.dart';
import 'package:library_management/services/analytics/daily_summary.dart';
import 'package:library_management/services/analytics/sale_math.dart';
import 'package:library_management/services/analytics/stock_alerts.dart';
import 'package:library_management/services/printing/code39.dart';
import 'package:library_management/services/printing/receipt_layout.dart';
import 'package:library_management/services/printing/receipt_lines_builder.dart';
import 'package:library_management/services/sales/cash_payment.dart';
import 'package:library_management/utils/formatters.dart';
import 'package:library_management/widgets/monogram_tile.dart';
import 'package:library_management/widgets/surface_card.dart';

Product _product({
  int? id,
  String name = 'منتج',
  double buy = 5,
  double sell = 10,
  double stock = 10,
  double minStock = 0,
  String? category,
}) =>
    Product(
      id: id,
      name: name,
      buyPrice: buy,
      sellPrice: sell,
      stock: stock,
      minStock: minStock,
      category: category,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

Sale _sale({
  required int id,
  required DateTime at,
  required double total,
  double tax = 0,
  double discount = 0,
  double paid = 0,
  String method = 'cash',
  String status = 'completed',
}) =>
    Sale(
      id: id,
      invoiceNumber: 'INV-$id',
      subtotal: total - tax,
      discount: discount,
      taxAmount: tax,
      totalAmount: total,
      paidAmount: paid == 0 ? total : paid,
      remainingAmount: total - (paid == 0 ? total : paid),
      paymentMethod: method,
      status: status,
      saleDate: at,
      createdAt: at,
      updatedAt: at,
    );

SaleItem _item({
  required int saleId,
  int? productId,
  String name = 'صنف',
  double quantity = 1,
  double unitPrice = 10,
  double? total,
}) =>
    SaleItem(
      saleId: saleId,
      productId: productId,
      productName: name,
      quantity: quantity,
      unitPrice: unitPrice,
      total: total ?? quantity * unitPrice,
      createdAt: DateTime(2026, 6, 1),
    );

void main() {
  group('line discounts', () {
    test('percent then amount, never above the line gross', () {
      expect(lineDiscountAmount(quantity: 2, unitPrice: 50, percent: 10), 10);
      expect(lineDiscountAmount(quantity: 2, unitPrice: 50, percent: 10, amount: 15), 25);
      expect(lineDiscountAmount(quantity: 1, unitPrice: 10, percent: 50, amount: 100), 10);
      expect(lineDiscountAmount(quantity: 1, unitPrice: 10, percent: -5, amount: -3), 0);
      expect(lineDiscountAmount(quantity: 0, unitPrice: 10, percent: 50), 0);
      expect(lineNetTotal(quantity: 3, unitPrice: 20, percent: 10, amount: 6), 48);
    });

    test('cart quote applies line discounts and invoice discount in order', () {
      final quote = computeCartQuote(
        lines: const <CartLineInput>[
          CartLineInput(quantity: 2, unitPrice: 50, percentDiscount: 10), // net 90
          CartLineInput(quantity: 1, unitPrice: 10), // net 10
        ],
        invoiceDiscount: 20,
        taxRate: 10,
      );
      expect(quote.subtotalBeforeLineDiscounts, 110);
      expect(quote.lineDiscountTotal, 10);
      expect(quote.totals.subtotal, 100);
      expect(quote.totals.discount, 20);
      expect(quote.totals.taxableBase, 80);
      expect(quote.totals.taxAmount, 8);
      expect(quote.totals.total, 88);
    });

    test('tax-exempt lines are left out of the tax base', () {
      final quote = computeCartQuote(
        lines: const <CartLineInput>[
          CartLineInput(quantity: 1, unitPrice: 100),
          CartLineInput(quantity: 1, unitPrice: 50, taxExempt: true),
        ],
        taxRate: 10,
      );
      expect(quote.totals.subtotal, 150);
      expect(quote.totals.taxableBase, 100);
      expect(quote.totals.taxAmount, 10);
      expect(quote.totals.total, 160);
    });

    test('computeSaleTotals keeps old results when nothing is exempt', () {
      final totals = computeSaleTotals(
        lineTotals: const <double>[100, 50],
        discount: 30,
        taxRate: 14,
        paidAmount: 200,
      );
      expect(totals.subtotal, 150);
      expect(totals.taxableBase, 120);
      expect(totals.taxAmount, closeTo(16.8, 0.001));
      expect(totals.total, closeTo(136.8, 0.001));
      expect(totals.change, closeTo(63.2, 0.001));
    });

    test('exempt totals share invoice discounts proportionally', () {
      final totals = computeSaleTotals(
        lineTotals: const <double>[100, 100],
        exemptLineTotals: const <double>[100],
        discount: 20,
        taxRate: 10,
      );
      expect(totals.subtotal, 200);
      expect(totals.taxableBase, 90);
      expect(totals.taxAmount, 9);
      expect(totals.total, 189);
    });

    test('all-exempt cart pays no tax', () {
      final quote = computeCartQuote(
        lines: const <CartLineInput>[
          CartLineInput(quantity: 2, unitPrice: 25, taxExempt: true),
        ],
        taxRate: 14,
      );
      expect(quote.totals.taxAmount, 0);
      expect(quote.totals.total, 50);
    });
  });

  group('stock cap helpers', () {
    test('quantity can never exceed available stock', () {
      expect(maxAddableQuantity(available: 5, inCart: 2), 3);
      expect(maxAddableQuantity(available: 2, inCart: 5), 0);
      expect(canSetCartQuantity(3, 3), isTrue);
      expect(canSetCartQuantity(3.01, 3), isFalse);
      expect(canSetCartQuantity(0, 0), isTrue);
      expect(clampCartQuantity(requested: 4, available: 3), isNull);
      expect(clampCartQuantity(requested: 2, available: 3), 2);
      expect(clampCartQuantity(requested: -1, available: 3), 0);
    });
  });

  group('cash payment', () {
    test('quick amounts start with the exact total then round up', () {
      expect(suggestCashAmounts(136.8), <double>[136.8, 140, 150, 200]);
      expect(suggestCashAmounts(100), <double>[100, 200, 500, 1000]);
      expect(suggestCashAmounts(0), isEmpty);
    });

    test('change and coverage', () {
      expect(cashChange(total: 136.8, tendered: 200), closeTo(63.2, 0.001));
      expect(cashChange(total: 50, tendered: 40), 0);
      expect(cashCoversTotal(total: 50, tendered: 50), isTrue);
      expect(cashCoversTotal(total: 50, tendered: 49.99), isFalse);
    });

    test('keypad buffer accepts digits and one decimal point', () {
      expect(appendCashDigit('', '.'), '0.');
      expect(appendCashDigit('12', '.'), '12.');
      expect(appendCashDigit('12.3', '4'), '12.34');
      expect(appendCashDigit('12.34', '5'), '12.34');
      expect(appendCashDigit('12', '.'), '12.');
      expect(appendCashDigit('12', 'x'), '12');
      expect(removeCashDigit('123'), '12');
      expect(removeCashDigit(''), '');
      expect(parseCashBuffer(''), 0);
      expect(parseCashBuffer('12.5'), 12.5);
    });
  });

  group('Code 39 receipt barcode', () {
    test('wraps the text in start/stop stars and encodes 9 elements per char', () {
      final encoding = encodeCode39('A');
      expect(encoding.text, '*A*');
      expect(encoding.bars.length, 15); // 3 chars × 5 bars
      // كل حرف 6 عناصر ضيقة + 3 عريضة، وبين الحروف فاصل
      expect(encoding.totalWidth, closeTo(3 * (6 * 2 + 3 * 5) + 2 * 2, 0.001));
    });

    test('uppercases and replaces unsupported characters', () {
      expect(normalizeCode39Input('inv-1 a'), 'INV-1 A');
      expect(normalizeCode39Input('a#b*'), 'A-B-');
      expect(encodeCode39Text('inv-2026'), '*INV-2026*');
    });
  });

  group('plain thermal receipt', () {
    test('42-column layout carries sale number, totals, tax, change and barcode', () {
      final sale = Sale(
        id: 1,
        invoiceNumber: 'INV-20261224-0001',
        customerName: 'عميل',
        subtotal: 100,
        taxAmount: 14,
        totalAmount: 114,
        paidAmount: 114,
        remainingAmount: 0,
        tenderedAmount: 150,
        changeAmount: 36,
        paymentMethod: 'cash',
        status: 'completed',
        saleDate: DateTime(2026, 12, 24, 14, 5),
        createdAt: DateTime(2026, 12, 24, 14, 5),
        updatedAt: DateTime(2026, 12, 24, 14, 5),
      );
      final items = <SaleItem>[_item(saleId: 1, name: 'قهوة', quantity: 2, unitPrice: 50, total: 100)];
      final text = buildSaleReceiptPlainText(
        sale: sale,
        items: items,
        storeName: 'متجر',
        paperWidthMm: 80,
      );
      final lines = text.split('\n').where((line) => line.isNotEmpty).toList();
      expect(lines, isNotEmpty);
      for (final line in lines) {
        expect(line.length, lessThanOrEqualTo(42));
      }
      expect(text, contains('INV-20261224-0001'));
      expect(text, contains('*INV-20261224-0001*'));
      expect(text, contains('TOTAL'));
      expect(text, contains('Tax'));
      expect(text, contains(Formatters.money(14)));
      expect(text, contains('Change'));
      expect(text, contains(Formatters.money(36)));
      // 58mm → 32 عموداً
      final narrow = buildSaleReceiptPlainText(
        sale: sale,
        items: items,
        storeName: 'متجر',
        paperWidthMm: 58,
      );
      for (final line in narrow.split('\n').where((line) => line.isNotEmpty)) {
        expect(line.length, lessThanOrEqualTo(32));
      }
      expect(charsPerLineForPaperWidth(80), 42);
      expect(charsPerLineForPaperWidth(58), 32);
    });
  });

  group('daily summary', () {
    test('aggregates takings, tax, hourly chart, methods and expected cash', () {
      final day = DateTime(2026, 12, 24);
      final sales = <Sale>[
        _sale(id: 1, at: DateTime(2026, 12, 24, 10, 15), total: 114, tax: 14, paid: 114, method: 'cash'),
        _sale(id: 2, at: DateTime(2026, 12, 24, 14, 30), total: 57, tax: 7, paid: 57, method: 'card'),
        _sale(id: 3, at: DateTime(2026, 12, 23, 12), total: 500, tax: 0, paid: 500, method: 'cash'),
        _sale(id: 4, at: DateTime(2026, 12, 24, 16), total: 80, tax: 0, paid: 80, method: 'cash', status: 'cancelled'),
      ];
      final items = <SaleItem>[
        _item(saleId: 1, productId: 7, name: 'قهوة', quantity: 2, unitPrice: 50, total: 100),
        _item(saleId: 2, productId: 8, name: 'كعك', quantity: 1, unitPrice: 50, total: 50),
        _item(saleId: 3, productId: 9, name: 'قديم', quantity: 9, unitPrice: 50, total: 450),
      ];
      final payments = <Payment>[
        Payment(type: 'debt_payment', amount: 50, paymentMethod: 'cash', paidAt: DateTime(2026, 12, 24, 11), createdAt: DateTime(2026, 12, 24, 11)),
        Payment(type: 'debt_payment', amount: 30, paymentMethod: 'card', paidAt: DateTime(2026, 12, 24, 12), createdAt: DateTime(2026, 12, 24, 12)),
        Payment(type: 'debt_payment', amount: 70, paymentMethod: 'cash', paidAt: DateTime(2026, 12, 23, 11), createdAt: DateTime(2026, 12, 23, 11)),
      ];
      final summary = buildDailySummary(day: day, sales: sales, items: items, debtPayments: payments);
      expect(summary.transactionCount, 2);
      expect(summary.grossSales, 171);
      expect(summary.takings, 171);
      expect(summary.taxTotal, 21);
      expect(summary.netSales, 150);
      expect(summary.averageSale, closeTo(85.5, 0.001));
      expect(summary.hourlyTakings, <int, double>{10: 114, 14: 57});
      expect(summary.cashTotal, 114);
      expect(summary.cardTotal, 57);
      expect(summary.creditTotal, 0);
      expect(summary.debtCollected, 50);
      expect(summary.expectedCash, 164);
      expect(summary.topProducts.first.name, 'قهوة');
      expect(summary.sales.first.id, 2);
    });

    test('empty day is all zeros', () {
      final summary = buildDailySummary(
        day: DateTime(2026, 12, 24),
        sales: const <Sale>[],
        items: const <SaleItem>[],
      );
      expect(summary.transactionCount, 0);
      expect(summary.takings, 0);
      expect(summary.averageSale, 0);
      expect(summary.hourlyTakings, isEmpty);
      expect(summary.topProducts, isEmpty);
    });
  });

  group('inventory urgency and value', () {
    test('out of stock first, then low by deficit, then the rest', () {
      final out = _product(id: 1, name: 'نافد', stock: 0, minStock: 10);
      final lowBig = _product(id: 2, name: 'ناقص كبير', stock: 2, minStock: 5);
      final lowSmall = _product(id: 3, name: 'ناقص صغير', stock: 4, minStock: 5);
      final ok = _product(id: 4, name: 'متوفر', stock: 20, minStock: 5);
      final sorted = sortProductsByUrgency(<Product>[ok, lowSmall, out, lowBig]);
      expect(sorted.map((p) => p.id).toList(), <int?>[1, 2, 3, 4]);
    });

    test('stock value at cost sums quantity × buy price', () {
      final value = inventoryValueAtCost(<Product>[
        _product(stock: 3, buy: 10),
        _product(stock: 2, buy: 7.5),
        _product(stock: 0, buy: 100),
      ]);
      expect(value, 45);
    });
  });

  group('product tile helpers', () {
    test('monogram picks the first two letters', () {
      expect(monogramFor('قهوة عربية'), 'قع');
      expect(monogramFor('شاي'), 'شا');
      expect(monogramFor('  '), '?');
    });

    test('shelf code falls back to a stable code from category and id', () {
      expect(shelfCodeFor(shelfCode: 'b-12', category: 'مشروبات', productId: 3), 'B-12');
      expect(shelfCodeFor(category: 'مشروبات', productId: 12), 'م-012');
      expect(shelfCodeFor(productId: 7), 'A-007');
    });
  });

  test('SurfaceCard widget is constructible', () {
    const card = SurfaceCard(child: SizedBox.shrink());
    expect(card.radius, 16);
  });
}
