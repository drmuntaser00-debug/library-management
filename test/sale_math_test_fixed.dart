import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/services/analytics/money_math.dart';
import 'package:library_management/services/analytics/sale_math.dart';

void main() {
  group('computeSaleTotals', () {
    test('tax is charged on the discounted base only', () {
      final totals = computeSaleTotals(
        lineTotals: <double>[100, 50],
        discount: 30,
        taxRate: 14,
        paidAmount: 200,
      );
      expect(totals.subtotal, 150);
      expect(totals.discount, 30);
      expect(totals.taxableBase, 120);
      expect(totals.taxAmount, closeTo(16.8, 0.001));
      expect(totals.total, closeTo(136.8, 0.001));
      expect(totals.paidAmount, closeTo(136.8, 0.001));
      expect(totals.remainingAmount, 0);
      expect(totals.change, closeTo(63.2, 0.001));
    });

    test('discount never exceeds the subtotal and points never exceed the rest', () {
      final totals = computeSaleTotals(
        lineTotals: <double>[80],
        discount: 500,
        pointsDiscount: 500,
        taxRate: 10,
      );
      expect(totals.subtotal, 80);
      expect(totals.discount, 80);
      expect(totals.pointsDiscount, 0);
      expect(totals.taxableBase, 0);
      expect(totals.total, 0);
      expect(totals.remainingAmount, 0);
    });

    test('ignores negative and invalid lines, and tax can be switched off', () {
      final totals = computeSaleTotals(
        lineTotals: <double>[25, -10, double.nan, 15],
        taxRate: 14,
        includeTax: false,
        paidAmount: 10,
      );
      expect(totals.subtotal, 40);
      expect(totals.taxAmount, 0);
      expect(totals.total, 40);
      expect(totals.remainingAmount, 30);
      expect(totals.change, 0);
    });

    test('rounds to two decimals for cash totals', () {
      final totals = computeSaleTotals(
        lineTotals: <double>[33.333, 33.333, 33.334],
        taxRate: 14,
      );
      expect(totals.subtotal, 100);
      expect(totals.taxAmount, 14);
      expect(totals.total, 114);
    });
  });

  test('round2 accepts num and keeps two decimals', () {
    expect(round2(1.005), closeTo(1.0, 0.001));
    expect(round2(2.675), closeTo(2.67, 0.02));
    expect(round2(0), 0);
  });
}
