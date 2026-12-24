import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/models/models.dart';
import 'package:library_management/services/reports/customer_statement.dart';
import 'package:library_management/services/reports/expiry_report.dart';
import 'package:library_management/services/reports/inventory_valuation.dart';
import 'package:library_management/services/reports/monthly_comparison.dart';
import 'package:library_management/services/reports/profit_report.dart';
import 'package:library_management/services/reports/top_debtors.dart';

void main() {
  final now = DateTime(2026, 3, 15);

  Subscriber subscriber(int id, {double debts = 0}) => Subscriber(
        id: id,
        name: 'S$id',
        debts: debts,
        subscriptionAmount: 100,
        registrationDate: DateTime(2026, 1, 1),
        createdAt: now,
        updatedAt: now,
      );

  Product product(int id, {double stock = 0, double buy = 5, double sell = 10, String? category}) => Product(
        id: id,
        name: 'P$id',
        stock: stock,
        buyPrice: buy,
        sellPrice: sell,
        category: category,
        createdAt: now,
        updatedAt: now,
      );

  test('customer statement totals sales, paid amounts and debt payments', () {
    final s = subscriber(1, debts: 7);
    final statement = buildCustomerStatement(
      subscriber: s,
      sales: <Sale>[
        Sale(
          invoiceNumber: 'INV-1',
          subscriberId: 1,
          totalAmount: 22,
          paidAmount: 5,
          saleDate: DateTime(2026, 3, 1),
          createdAt: now,
          updatedAt: now,
        ),
        Sale(
          invoiceNumber: 'INV-2',
          subscriberId: 2,
          totalAmount: 50,
          paidAmount: 50,
          saleDate: DateTime(2026, 3, 2),
          createdAt: now,
          updatedAt: now,
        ),
      ],
      debtEntries: <DebtEntry>[
        DebtEntry(subscriberId: 1, type: 'payment', amount: 10, balanceAfter: 7, createdAt: DateTime(2026, 3, 3)),
        DebtEntry(subscriberId: 1, saleId: 9, type: 'charge', amount: 17, balanceAfter: 17, createdAt: DateTime(2026, 3, 1)),
        DebtEntry(subscriberId: 1, type: 'charge', amount: 4, balanceAfter: 11, createdAt: DateTime(2026, 3, 4)),
      ],
    );
    expect(statement.lines.length, 3);
    expect(statement.totalDebit, closeTo(26, 0.001));
    expect(statement.totalCredit, closeTo(15, 0.001));
    expect(statement.closingBalance, closeTo(11, 0.001));
  });

  test('inventory valuation totals stock at buy price', () {
    final valuation = buildInventoryValuation(<Product>[
      product(1, stock: 10, buy: 5),
      product(2, stock: 0, buy: 100),
      product(3, stock: 4, buy: 2.5),
    ]);
    expect(valuation.rows.length, 2);
    expect(valuation.totalCost, closeTo(60, 0.001));
    expect(valuation.rows.first.product.id, 1);
  });

  test('profit report groups by product and category', () {
    final report = buildProfitReport(
      products: <Product>[product(1, buy: 4, category: 'books'), product(2, buy: 50, category: 'toys')],
      items: <SaleItem>[
        SaleItem(saleId: 1, productId: 1, productName: 'P1', quantity: 3, unitPrice: 10, total: 30, createdAt: now),
        SaleItem(saleId: 1, productId: 2, productName: 'P2', quantity: 1, unitPrice: 80, total: 80, createdAt: now),
      ],
    );
    expect(report.totalRevenue, 110);
    expect(report.totalCost, 62);
    expect(report.totalProfit, 48);
    expect(report.byProduct.first.name, 'P2');
    expect(report.byCategory.length, 2);
  });

  test('monthly comparison computes revenue, orders and change', () {
    final rows = buildMonthlyComparison(
      <Sale>[
        Sale(invoiceNumber: 'A', totalAmount: 100, saleDate: DateTime(2026, 2, 3), createdAt: now, updatedAt: now),
        Sale(invoiceNumber: 'B', totalAmount: 150, saleDate: DateTime(2026, 3, 4), createdAt: now, updatedAt: now),
      ],
      months: 3,
      reference: now,
    );
    expect(rows.length, 3);
    expect(rows[1].revenue, 100);
    expect(rows[2].revenue, 150);
    expect(rows[2].orders, 1);
    expect(rows[2].changePercent, closeTo(50, 0.001));
  });

  test('top debtors are sorted and share of total', () {
    final list = topDebtors(<Subscriber>[subscriber(1, debts: 25), subscriber(2, debts: 75), subscriber(3)], limit: 2);
    expect(list.length, 2);
    expect(list.first.subscriber.id, 2);
    expect(list.first.sharePercent, closeTo(75, 0.001));
  });

  test('expiry report filters by window and sorts by days left', () {
    final rows = buildExpiryReport(
      <ProductBatch>[
        ProductBatch(productId: 1, batchNo: 'A', expiryDate: DateTime(2026, 4, 1), quantity: 5, createdAt: now, updatedAt: now),
        ProductBatch(productId: 1, batchNo: 'B', expiryDate: DateTime(2026, 3, 10), quantity: 2, createdAt: now, updatedAt: now),
        ProductBatch(productId: 1, batchNo: 'C', expiryDate: DateTime(2026, 3, 20), quantity: 0, createdAt: now, updatedAt: now),
        ProductBatch(productId: 1, batchNo: 'D', expiryDate: DateTime(2026, 12, 1), quantity: 9, createdAt: now, updatedAt: now),
      ],
      withinDays: 30,
      now: now,
    );
    expect(rows.length, 2);
    expect(rows.first.batch.batchNo, 'B');
    expect(rows.first.expired, isTrue);
    expect(rows.last.daysLeft, 17);
  });
}
