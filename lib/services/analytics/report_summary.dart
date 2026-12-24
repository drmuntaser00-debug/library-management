import '../../models/models.dart';
import 'money_math.dart';

class ReportSummary {
  const ReportSummary({
    required this.salesCount,
    required this.revenue,
    required this.averageSale,
    required this.maxSale,
    required this.totalDiscount,
    required this.totalTax,
    required this.totalPaid,
    required this.totalRemaining,
  });

  final int salesCount;
  final double revenue;
  final double averageSale;
  final double maxSale;
  final double totalDiscount;
  final double totalTax;
  final double totalPaid;
  final double totalRemaining;
}

/// ملخص تقرير مالي: يشمل الفواتير المكتملة فقط (لا الملغاة ولا الطلبات المعلقة).
ReportSummary buildReportSummary(List<Sale> sales) {
  final counted = sales
      .where((s) => s.deletedAt == null && s.status == 'completed')
      .toList();
  if (counted.isEmpty) {
    return const ReportSummary(
      salesCount: 0,
      revenue: 0,
      averageSale: 0,
      maxSale: 0,
      totalDiscount: 0,
      totalTax: 0,
      totalPaid: 0,
      totalRemaining: 0,
    );
  }
  var revenue = 0.0;
  var maxSale = 0.0;
  var discount = 0.0;
  var tax = 0.0;
  var paid = 0.0;
  var remaining = 0.0;
  for (final sale in counted) {
    revenue += sale.totalAmount;
    if (sale.totalAmount > maxSale) maxSale = sale.totalAmount;
    discount += sale.discount;
    tax += sale.taxAmount;
    paid += sale.paidAmount;
    remaining += sale.remainingAmount;
  }
  return ReportSummary(
    salesCount: counted.length,
    revenue: round2(revenue),
    averageSale: round2(safeDivide(revenue, counted.length.toDouble())),
    maxSale: round2(maxSale),
    totalDiscount: round2(discount),
    totalTax: round2(tax),
    totalPaid: round2(paid),
    totalRemaining: round2(remaining),
  );
}
