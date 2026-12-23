import 'package:flutter/foundation.dart';

import '../data/repositories/product_repository.dart';
import '../data/repositories/sales_repository.dart';
import '../data/repositories/subscriber_repository.dart';

/// مدير الحالة المالية الموحد. يقرأ أرقامه من SQLite عبر المستودعات ولا يوجد أي اتصال شبكي.
class FinancialStateManager extends ChangeNotifier {
  FinancialStateManager({
    required this.salesRepository,
    required this.subscriberRepository,
    required this.productRepository,
  });

  final SalesRepository salesRepository;
  final SubscriberRepository subscriberRepository;
  final ProductRepository productRepository;

  bool isLoading = false;
  String? errorMessage;

  double totalSales = 0;
  double todaySales = 0;
  double monthSales = 0;
  double averageSale = 0;
  int salesCount = 0;

  double totalDebts = 0;
  int debtorsCount = 0;

  double totalInventoryValue = 0;
  double totalPurchases = 0;
  int totalProducts = 0;
  int lowStockCount = 0;
  int outOfStockCount = 0;

  double get profit => totalSales - totalPurchases;

  double get profitMargin => totalSales > 0 ? (profit / totalSales) * 100 : 0.0;

  Future<void> loadFinancialOverview({
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      final stats = await salesRepository.salesStats(startDate: startDate, endDate: endDate);
      final inventory = await productRepository.inventoryStats();
      final debts = await subscriberRepository.debtStats();
      final purchases = await salesRepository.totalPurchasesCost();

      totalSales = (stats['totalSales'] as num?)?.toDouble() ?? 0;
      todaySales = (stats['todaySales'] as num?)?.toDouble() ?? 0;
      monthSales = (stats['monthSales'] as num?)?.toDouble() ?? 0;
      averageSale = (stats['averageSale'] as num?)?.toDouble() ?? 0;
      salesCount = (stats['totalTransactions'] as num?)?.toInt() ?? 0;

      totalDebts = (debts['totalDebts'] as num?)?.toDouble() ?? 0;
      debtorsCount = (debts['debtorsCount'] as num?)?.toInt() ?? 0;

      totalInventoryValue = (inventory['totalInventoryValue'] as num?)?.toDouble() ?? 0;
      totalProducts = (inventory['totalProducts'] as num?)?.toInt() ?? 0;
      lowStockCount = (inventory['lowStockCount'] as num?)?.toInt() ?? 0;
      outOfStockCount = (inventory['outOfStockCount'] as num?)?.toInt() ?? 0;
      totalPurchases = purchases;
    } catch (e) {
      errorMessage = e.toString();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refresh() => loadFinancialOverview();
}
