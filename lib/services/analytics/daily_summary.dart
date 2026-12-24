import '../../models/models.dart';
import 'money_math.dart';
import 'top_products.dart';

/// ملخص يوم واحد لنقطة البيع (شاشة «ملخص اليوم» / إغلاق اليوم).
///
/// التعريفات المستخدمة:
/// - [grossSales]: إجمالي الفواتير المكتملة شامل الضريبة.
/// - [takings]: المحصّل الفعلي (المدفوع) من الفواتير.
/// - [netSales]: صافي المبيعات = الإجمالي − الضريبة.
/// - [averageSale]: متوسط الفاتورة = الإجمالي ÷ عدد الفواتير.
/// - [expectedCash]: النقدية المتوقعة في الدرج = المحصّل النقدي من الفواتير
///   + النقد المحصّل من سداد الديون في نفس اليوم.
class DailySummaryData {
  const DailySummaryData({
    required this.day,
    required this.sales,
    required this.grossSales,
    required this.takings,
    required this.netSales,
    required this.taxTotal,
    required this.discountTotal,
    required this.transactionCount,
    required this.averageSale,
    required this.hourlyTakings,
    required this.cashTotal,
    required this.cardTotal,
    required this.creditTotal,
    required this.debtCollected,
    required this.expectedCash,
    required this.topProducts,
  });

  final DateTime day;

  /// فواتير اليوم المكتملة مرتبة من الأحدث للأقدم.
  final List<Sale> sales;
  final double grossSales;
  final double takings;
  final double netSales;
  final double taxTotal;
  final double discountTotal;
  final int transactionCount;
  final double averageSale;

  /// إجمالي الفواتير لكل ساعة (الساعات التي فيها مبيعات فقط، مرتبة).
  final Map<int, double> hourlyTakings;

  /// المحصّل من الفواتير حسب طريقة الدفع.
  final double cashTotal;
  final double cardTotal;
  final double creditTotal;

  /// نقد محصّل من سداد الديون في نفس اليوم.
  final double debtCollected;

  /// النقدية المتوقعة في الدرج.
  final double expectedCash;
  final List<ProductSalesSummary> topProducts;

  double get cardAndCredit => round2(cardTotal + creditTotal);
}

bool _isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// يبني ملخص اليوم من فواتيره وبنودها ومدفوعات الديون (كلها بيانات محلية).
DailySummaryData buildDailySummary({
  required DateTime day,
  required List<Sale> sales,
  required List<SaleItem> items,
  List<Payment> debtPayments = const <Payment>[],
}) {
  final daySales = sales
      .where(
        (sale) =>
            sale.deletedAt == null &&
            sale.status == 'completed' &&
            _isSameDay(sale.saleDate, day),
      )
      .toList()
    ..sort((a, b) => b.saleDate.compareTo(a.saleDate));
  final ids = daySales.map((s) => s.id).whereType<int>().toSet();
  final dayItems = items.where((item) => ids.contains(item.saleId)).toList();

  var gross = 0.0;
  var takings = 0.0;
  var tax = 0.0;
  var discount = 0.0;
  var cash = 0.0;
  var card = 0.0;
  var credit = 0.0;
  final hourly = <int, double>{};
  for (final sale in daySales) {
    gross += sale.totalAmount;
    takings += sale.paidAmount;
    tax += sale.taxAmount;
    discount += sale.discount;
    final hour = sale.saleDate.hour;
    hourly[hour] = (hourly[hour] ?? 0) + sale.totalAmount;
    final method = sale.paymentMethod.trim().toLowerCase();
    if (method == 'cash') {
      cash += sale.paidAmount;
    } else if (method == 'card') {
      card += sale.paidAmount;
    } else {
      credit += sale.paidAmount;
    }
  }

  var debtCash = 0.0;
  for (final payment in debtPayments) {
    if (payment.type != 'debt_payment') continue;
    if (!_isSameDay(payment.paidAt, day)) continue;
    final method = (payment.paymentMethod ?? 'cash').trim().toLowerCase();
    if (method.isEmpty || method == 'cash') debtCash += payment.amount;
  }

  final hours = hourly.keys.toList()..sort();
  return DailySummaryData(
    day: day,
    sales: daySales,
    grossSales: round2(gross),
    takings: round2(takings),
    netSales: round2(gross - tax),
    taxTotal: round2(tax),
    discountTotal: round2(discount),
    transactionCount: daySales.length,
    averageSale: daySales.isEmpty ? 0 : round2(gross / daySales.length),
    hourlyTakings: <int, double>{
      for (final hour in hours) hour: round2(hourly[hour] ?? 0),
    },
    cashTotal: round2(cash),
    cardTotal: round2(card),
    creditTotal: round2(credit),
    debtCollected: round2(debtCash),
    expectedCash: round2(cash + debtCash),
    topProducts: topProductsByQuantity(dayItems, limit: 5),
  );
}
