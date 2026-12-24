import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/l10n/strings_ar.dart';
import 'package:library_management/models/models.dart';
import 'package:library_management/services/export/excel_products_export.dart';
import 'package:library_management/services/export/excel_sales_export.dart';
import 'package:library_management/services/export/excel_subscribers_export.dart';

void main() {
  final now = DateTime(2026, 12, 23);

  test('products excel produces a non-empty xlsx (zip) blob', () {
    final bytes = buildProductsExcel(<Product>[
      Product(
        id: 1,
        name: 'دفتر',
        barcode: 'P1',
        category: 'قرطاسية',
        buyPrice: 5,
        sellPrice: 10,
        stock: 12,
        minStock: 2,
        unit: 'قطعة',
        createdAt: now,
        updatedAt: now,
      ),
    ], AppStringsAr);
    expect(bytes.length, greaterThan(100));
    // توقيع ملف zip/xlsx
    expect(bytes[0], 0x50);
    expect(bytes[1], 0x4B);
  });

  test('subscribers and sales excel build without throwing', () {
    final subscribersBytes = buildSubscribersExcel(<Subscriber>[
      Subscriber(
        id: 1,
        name: 'أحمد',
        phone: '01000000000',
        status: 'active',
        subscriptionAmount: 100,
        endDate: now,
        debts: 20,
        registrationDate: now,
        createdAt: now,
        updatedAt: now,
      ),
    ], AppStringsAr);
    expect(subscribersBytes, isNotEmpty);

    final salesBytes = buildSalesExcel(<Sale>[
      Sale(
        id: 1,
        invoiceNumber: 'INV-20261223-0001',
        customerName: 'عميل',
        subtotal: 100,
        totalAmount: 100,
        paidAmount: 100,
        saleDate: now,
        createdAt: now,
        updatedAt: now,
      ),
    ], AppStringsAr);
    expect(salesBytes, isNotEmpty);
  });
}
