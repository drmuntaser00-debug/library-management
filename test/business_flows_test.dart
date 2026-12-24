import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/models/models.dart';
import 'package:library_management/services/catalog/composite_products.dart';
import 'package:library_management/services/sales/gym_flows.dart';
import 'package:library_management/services/sales/sales_flows.dart';

Product _product(int id, {double price = 10, String name = 'P'}) => Product(
      id: id,
      name: name,
      sellPrice: price,
      buyPrice: 5,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

SaleItemDraft _draft(int productId, double quantity, {double price = 10}) =>
    SaleItemDraft(
      productId: productId,
      productName: 'P$productId',
      quantity: quantity,
      unitPrice: price,
    );

Subscriber _subscriber(int id, {double debts = 0, DateTime? lastPay}) => Subscriber(
      id: id,
      name: 'S$id',
      debts: debts,
      subscriptionAmount: 100,
      registrationDate: DateTime(2026, 1, 1),
      lastPaymentDate: lastPay,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

Sale _sale({
  double total = 100,
  double paid = 100,
  double sub = 100,
  double tax = 0,
  double discount = 0,
  String method = 'cash',
  String status = 'completed',
}) =>
    Sale(
      id: 1,
      invoiceNumber: 'INV-1',
      subtotal: sub,
      taxAmount: tax,
      discount: discount,
      totalAmount: total,
      paidAmount: paid,
      remainingAmount: total - paid,
      paymentMethod: method,
      status: status,
      saleDate: DateTime(2026, 6, 1, 12),
      createdAt: DateTime(2026, 6, 1, 12),
      updatedAt: DateTime(2026, 6, 1, 12),
    );

void main() {
  group('recipes, bundles and stations', () {
    final recipe = Recipe(
      productId: 100,
      station: KitchenStation.grill,
      ingredients: const <RecipeIngredient>[
        RecipeIngredient(ingredientProductId: 1, quantityPerUnit: 0.25),
        RecipeIngredient(ingredientProductId: 2, quantityPerUnit: 200),
      ],
    );

    test('a grilled dish deducts its ingredients from stock', () {
      final consumptions = recipeConsumptions(
        items: <SaleItemDraft>[_draft(100, 2)],
        recipes: <Recipe>[recipe],
      );
      expect(consumptions.length, 2);
      expect(consumptions.first.quantity, 0.5);
      expect(consumptions.last.quantity, 400);
      expect(consumptions.first.station, KitchenStation.grill);
    });

    test('bundles expand into components instead of selling themselves', () {
      const bundle = ProductBundle(
        id: 900,
        name: 'وجبة عائلية',
        bundlePrice: 80,
        components: <BundleComponent>[
          BundleComponent(productId: 1, quantity: 2),
          BundleComponent(productId: 2, quantity: 1),
        ],
      );
      final consumptions = expandBundles(
        items: <SaleItemDraft>[_draft(900, 1), _draft(3, 1)],
        bundles: const <ProductBundle>[bundle],
      );
      expect(consumptions.any((c) => c.productId == 900), isFalse);
      expect(consumptions.firstWhere((c) => c.productId == 1).quantity, 2);
      expect(consumptions.firstWhere((c) => c.productId == 2).quantity, 1);
      expect(consumptions.firstWhere((c) => c.productId == 3).quantity, 1);
    });

    test('duplicate consumptions merge and shortages are reported', () {
      final merged = mergeConsumptions(<StockConsumption>[
        const StockConsumption(productId: 1, quantity: 1, reason: 'sale'),
        const StockConsumption(productId: 1, quantity: 2, reason: 'recipe'),
      ]);
      expect(merged.length, 1);
      expect(merged.first.quantity, 3);

      final missing = insufficientStock(
        consumptions: merged,
        stockByProduct: <int, double>{1: 2},
        nameByProduct: <int, String>{1: 'لحم'},
      );
      expect(missing, <String>['لحم']);
    });

    test('tickets split by station so the grill and bar print separately', () {
      final tickets = ticketsByStation(
        items: <SaleItemDraft>[_draft(100, 1), _draft(5, 2)],
        recipes: <Recipe>[recipe],
      );
      expect(tickets[KitchenStation.grill]!.length, 1);
      expect(tickets[KitchenStation.kitchen]!.length, 1);
    });

    test('bundle saving shows the customer the difference', () {
      const bundle = ProductBundle(
        id: 1,
        name: 'b',
        bundlePrice: 80,
        components: <BundleComponent>[BundleComponent(productId: 1, quantity: 2)],
      );
      expect(bundleSaving(bundle, <int, double>{1: 50}), 20);
    });
  });

  group('pricing, coupons and split bills', () {
    test('customer price wins over tier price and base price', () {
      final product = _product(1, price: 100);
      expect(resolvePrice(product: product, tier: PriceTier.retail), 100);
      expect(
        resolvePrice(
          product: product,
          tier: PriceTier.wholesale,
          tierPrices: const <TierPrice>[
            TierPrice(productId: 1, tier: PriceTier.wholesale, price: 80),
          ],
        ),
        80,
      );
      expect(
        resolvePrice(product: product, tier: PriceTier.wholesale, customerPrice: 70),
        70,
      );
    });

    test('wholesale tier applies from the quantity threshold', () {
      expect(tierForQuantity(4), PriceTier.retail);
      expect(tierForQuantity(12), PriceTier.wholesale);
    });

    test('coupon respects minimum invoice and maximum discount', () {
      const coupon = Coupon(code: 'SAVE', percent: 10, minInvoice: 100, maxDiscount: 30);
      expect(coupon.discountFor(50), 0);
      expect(coupon.discountFor(200), 20);
      const capped = Coupon(code: 'BIG', percent: 50, maxDiscount: 30);
      expect(capped.discountFor(200), 30);
      const flat = Coupon(code: 'FLAT', percent: 0, amount: 25);
      expect(flat.discountFor(100), 25);
    });

    test('split payments must add up to the invoice total', () {
      const parts = <SplitPayment>[
        SplitPayment(method: 'cash', amount: 40),
        SplitPayment(method: 'card', amount: 60),
      ];
      expect(splitRemainder(100, parts), 0);
      expect(splitRemainder(100, const <SplitPayment>[SplitPayment(method: 'cash', amount: 40)]), 60);
    });
  });

  group('returns and shift close', () {
    test('refund follows the line share and what was actually paid', () {
      final sale = _sale(total: 114, paid: 100, sub: 100, tax: 14);
      final item = SaleItem(
        saleId: 1,
        productId: 1,
        productName: 'P1',
        quantity: 4,
        unitPrice: 25,
        total: 100,
        createdAt: DateTime(2026, 6, 1),
      );
      final refund = refundForReturn(item: item, returnedQuantity: 2, sale: sale);
      expect(refund, greaterThan(0));
      expect(refund, lessThanOrEqualTo(100));
      expect(refundForReturn(item: item, returnedQuantity: 0, sale: sale), 0);
    });

    test('Z report counts completed sales only and sums payment methods', () {
      final report = buildShiftReport(<Sale>[
        _sale(total: 100, paid: 100, method: 'cash'),
        _sale(total: 50, paid: 20, method: 'credit'),
        _sale(total: 999, paid: 999, status: 'cancelled'),
      ]);
      expect(report.salesCount, 2);
      expect(report.gross, 150);
      expect(report.collected, 120);
      expect(report.credit, 30);
      expect(report.byMethod['cash'], 100);
      expect(report.averageInvoice, 75);
    });

    test('target progress and commission bonus', () {
      final progress = targetProgress(1200, 1000);
      expect(progress.percent, 120);
      expect(progress.reached, isTrue);
      const target = SalesTarget(userId: 1, targetAmount: 1000, commissionPercent: 2, bonus: 100);
      expect(target.commissionFor(500), 10);
      expect(target.commissionFor(1000), 120);
    });
  });

  group('wallets, aging and limits', () {
    test('wallet ledger nets top-ups against redemptions', () {
      final ledger = buildWalletLedger(const <WalletTransaction>[
        WalletTransaction(amount: 200, type: 'topup'),
        WalletTransaction(amount: 50, type: 'redeem'),
      ]);
      expect(ledger.balance, 150);
    });

    test('aging buckets spread debts by days since last payment', () {
      final now = DateTime(2026, 6, 30);
      final report = buildAgingReport(<Subscriber>[
        _subscriber(1, debts: 100, lastPay: now.subtract(const Duration(days: 10))),
        _subscriber(2, debts: 50, lastPay: now.subtract(const Duration(days: 45))),
        _subscriber(3, debts: 25, lastPay: now.subtract(const Duration(days: 200))),
      ], now: now);
      expect(report.total, 175);
      expect(report.buckets.firstWhere((b) => b.label == '0-30').total, 100);
      expect(report.buckets.firstWhere((b) => b.label == '31-60').total, 50);
      expect(report.buckets.firstWhere((b) => b.label == '90+').total, 25);
    });

    test('credit limit blocks the extra debt only when exceeded', () {
      expect(withinCreditLimit(currentDebt: 100, newAmount: 50, creditLimit: 200), isTrue);
      expect(withinCreditLimit(currentDebt: 180, newAmount: 50, creditLimit: 200), isFalse);
      expect(withinCreditLimit(currentDebt: 900, newAmount: 50, creditLimit: 0), isTrue);
    });

    test('feedback summary averages only valid stars', () {
      final summary = summarizeRatings(<int>[5, 4, 0, 3]);
      expect(summary.count, 3);
      expect(summary.average, closeTo(4, 0.01));
      expect(summary.positive, isTrue);
      expect(summarizeRatings(<int>[]).count, 0);
    });
  });

  group('gym flows', () {
    test('freeze extends the end date by the frozen days', () {
      final end = DateTime(2026, 7, 1);
      expect(freezeMembership(end, freezeDays: 15), DateTime(2026, 7, 16));
      expect(freezeMembership(null, freezeDays: 15), isNull);
      expect(freezeMembership(end, freezeDays: 0), end);
    });

    test('pro-rata price and refundable value follow the used days', () {
      expect(proRataPrice(monthlyPrice: 300, days: 10), 100);
      final refund = refundableMembershipValue(
        price: 300,
        start: DateTime(2026, 6, 1),
        end: DateTime(2026, 7, 1),
        cancelAt: DateTime(2026, 6, 16),
      );
      expect(refund, closeTo(150, 0.01));
    });

    test('class capacity and waitlist estimates', () {
      final slot = ClassSlot(
        id: 1,
        name: 'CrossFit',
        capacity: 2,
        booked: 2,
        startsAt: DateTime(2026, 6, 1, 18),
      );
      expect(slot.isFull, isTrue);
      expect(bookClass(slot), isFalse);

      final queue = <WaitlistEntry>[
        WaitlistEntry(id: 1, guests: 2, joinedAt: DateTime(2026, 6, 1, 19)),
        WaitlistEntry(id: 2, guests: 2, joinedAt: DateTime(2026, 6, 1, 19, 5)),
        WaitlistEntry(id: 3, guests: 2, joinedAt: DateTime(2026, 6, 1, 19, 10)),
      ];
      expect(estimateWaitMinutes(queue, tableSeatsAvailable: 4), 90);
      expect(estimateWaitMinutes(const <WaitlistEntry>[], tableSeatsAvailable: 4), 0);
    });

    test('session volume and table booking conflicts', () {
      expect(sessionVolume(sets: 4, reps: 10, weight: 50), 2000);
      expect(sessionVolume(sets: 0, reps: 10, weight: 50), 0);
      expect(
        tableBookingConflicts(
          aStart: DateTime(2026, 6, 1, 19),
          aEnd: DateTime(2026, 6, 1, 21),
          bStart: DateTime(2026, 6, 1, 20),
          bEnd: DateTime(2026, 6, 1, 22),
        ),
        isTrue,
      );
      expect(
        tableBookingConflicts(
          aStart: DateTime(2026, 6, 1, 19),
          aEnd: DateTime(2026, 6, 1, 20),
          bStart: DateTime(2026, 6, 1, 20),
          bEnd: DateTime(2026, 6, 1, 21),
        ),
        isFalse,
      );
    });
  });
}
