import '../../models/models.dart';
import '../analytics/money_math.dart';

/// شريحة سعرية: تجزئة أو جملة أو عميل معين.
enum PriceTier { retail, wholesale, vip }

/// سعر خاص لمنتج أو لنسبة خصم على العميل.
class TierPrice {
  const TierPrice({required this.productId, required this.tier, required this.price});

  final int productId;
  final PriceTier tier;
  final double price;
}

/// أحقية السعر: سعر العميل الخاص أولاً، ثم الشريحة، ثم سعر البيع الأساسي.
double resolvePrice({
  required Product product,
  required PriceTier tier,
  List<TierPrice> tierPrices = const <TierPrice>[],
  double? customerPrice,
}) {
  if (customerPrice != null && customerPrice >= 0) return round2(customerPrice);
  for (final row in tierPrices) {
    if (row.productId == product.id && row.tier == tier) return round2(row.price);
  }
  return round2(product.sellPrice);
}

/// تحديد الشريحة من كمية الشراء.
PriceTier tierForQuantity(double quantity, {double wholesaleFrom = 10}) =>
    quantity >= wholesaleFrom ? PriceTier.wholesale : PriceTier.retail;

/// قسيمة خصم: نسبة أو مبلغ، بحد أدنى للفاتورة وسقف للخصم.
class Coupon {
  const Coupon({
    required this.code,
    required this.percent,
    this.amount = 0,
    this.minInvoice = 0,
    this.maxDiscount = 0,
    this.active = true,
  });

  final String code;
  final double percent;
  final double amount;
  final double minInvoice;
  final double maxDiscount;
  final bool active;

  double discountFor(double invoiceTotal) {
    if (!active || invoiceTotal < minInvoice) return 0;
    final raw = percent > 0 ? invoiceTotal * percent / 100 : amount;
    var value = raw < 0 ? 0.0 : raw;
    if (maxDiscount > 0 && value > maxDiscount) value = maxDiscount;
    if (value > invoiceTotal) value = invoiceTotal;
    return round2(value);
  }
}

/// تقسيم فاتورة على عدة دفعين (سبليت).
class SplitPayment {
  const SplitPayment({required this.method, required this.amount});

  final String method;
  final double amount;
}

/// يتحقق أن مجموع الأجزاء يساوي الإجمالي ويعيد الفرق (موجب = ناقص).
double splitRemainder(double total, List<SplitPayment> parts) {
  var paid = 0.0;
  for (final part in parts) {
    if (part.amount > 0) paid += part.amount;
  }
  return round2(total - paid);
}

/// مرتجع/استبدال: قيمة الإرجاع لا تزيد عن سعر البند المبيع ولا عن المدفوع فعلاً.
double refundForReturn({
  required SaleItem item,
  required double returnedQuantity,
  required Sale sale,
  bool toWallet = false,
}) {
  if (returnedQuantity <= 0 || item.quantity <= 0) return 0;
  final qty = returnedQuantity > item.quantity ? item.quantity : returnedQuantity;
  final lineShare = item.total * (qty / item.quantity);
  final invoiceShare = sale.totalAmount > 0 && sale.subtotal > 0
      ? lineShare * (sale.totalAmount / sale.subtotal)
      : lineShare;
  final paidRatio = sale.totalAmount > 0
      ? (sale.paidAmount / sale.totalAmount).clamp(0.0, 1.0)
      : 1.0;
  return round2(invoiceShare * paidRatio);
}

/// تقرير إغلاق الوردية (Z): مبيعات ومدفوعات ومتبقي ومتوسط الفاتورة.
class ShiftReport {
  const ShiftReport({
    required this.salesCount,
    required this.gross,
    required this.discount,
    required this.tax,
    required this.collected,
    required this.credit,
    required this.byMethod,
  });

  final int salesCount;
  final double gross;
  final double discount;
  final double tax;
  final double collected;
  final double credit;
  final Map<String, double> byMethod;

  double get averageInvoice => salesCount == 0 ? 0 : round2(gross / salesCount);
}

ShiftReport buildShiftReport(List<Sale> sales) {
  var gross = 0.0;
  var discount = 0.0;
  var tax = 0.0;
  var collected = 0.0;
  var credit = 0.0;
  final byMethod = <String, double>{};
  var count = 0;
  for (final sale in sales) {
    if (sale.deletedAt != null || sale.status != 'completed') continue;
    count++;
    gross += sale.totalAmount;
    discount += sale.discount;
    tax += sale.taxAmount;
    collected += sale.paidAmount;
    credit += sale.remainingAmount;
    byMethod[sale.paymentMethod] = (byMethod[sale.paymentMethod] ?? 0) + sale.paidAmount;
  }
  return ShiftReport(
    salesCount: count,
    gross: round2(gross),
    discount: round2(discount),
    tax: round2(tax),
    collected: round2(collected),
    credit: round2(credit),
    byMethod: byMethod.map((key, value) => MapEntry(key, round2(value))),
  );
}

/// هدف بيعي وحافز الموظف.
class SalesTarget {
  const SalesTarget({
    required this.userId,
    required this.targetAmount,
    this.commissionPercent = 0,
    this.bonus = 0,
  });

  final int userId;
  final double targetAmount;
  final double commissionPercent;
  final double bonus;

  double commissionFor(double achieved) {
    if (achieved <= 0) return 0;
    final value = achieved * commissionPercent / 100;
    if (achieved >= targetAmount && targetAmount > 0) return round2(value + bonus);
    return round2(value);
  }

  double get progressPercent =>
      targetAmount <= 0 ? 0 : round2((targetAmount == 0 ? 0 : 0) + 0);
}

/// نسبة التقدم نحو الهدف.
class TargetProgress {
  const TargetProgress({required this.achieved, required this.target});

  final double achieved;
  final double target;

  double get percent => target <= 0 ? 0 : round2(achieved / target * 100);
  bool get reached => target > 0 && achieved >= target;
}

TargetProgress targetProgress(double achieved, double target) =>
    TargetProgress(achieved: round2(achieved), target: round2(target));

/// محفظة عميل/بطاقة هدايا: رصيد مدين/دائن بسيط.
class WalletLedger {
  const WalletLedger({required this.balance, required this.transactions});

  final double balance;
  final List<WalletTransaction> transactions;
}

class WalletTransaction {
  const WalletTransaction({required this.amount, required this.type, this.note});

  final double amount;
  final String type;
  final String? note;
}

WalletLedger buildWalletLedger(List<WalletTransaction> transactions) {
  var balance = 0.0;
  for (final tx in transactions) {
    balance += tx.type == 'redeem' ? -tx.amount : tx.amount;
  }
  return WalletLedger(balance: round2(balance), transactions: transactions);
}

/// أعمار الديون: 0-30 / 31-60 / 61-90 / أكثر.
class AgingBucket {
  const AgingBucket({required this.label, required this.total, required this.count});

  final String label;
  final double total;
  final int count;
}

class AgingReport {
  const AgingReport({required this.buckets, required this.total});

  final List<AgingBucket> buckets;
  final double total;
}

AgingReport buildAgingReport(List<Subscriber> subscribers, {DateTime? now}) {
  final reference = now ?? DateTime.now();
  final totals = <String, double>{'0-30': 0, '31-60': 0, '61-90': 0, '90+': 0};
  final counts = <String, int>{'0-30': 0, '31-60': 0, '61-90': 0, '90+': 0};
  var total = 0.0;
  for (final subscriber in subscribers) {
    if (subscriber.debts <= 0) continue;
    final since = subscriber.lastPaymentDate ?? subscriber.registrationDate;
    final days = reference.difference(since).inDays;
    final key = days <= 30 ? '0-30' : (days <= 60 ? '31-60' : (days <= 90 ? '61-90' : '90+'));
    totals[key] = (totals[key] ?? 0) + subscriber.debts;
    counts[key] = (counts[key] ?? 0) + 1;
    total += subscriber.debts;
  }
  return AgingReport(
    buckets: <AgingBucket>[
      for (final key in <String>['0-30', '31-60', '61-90', '90+'])
        AgingBucket(label: key, total: round2(totals[key] ?? 0), count: counts[key] ?? 0),
    ],
    total: round2(total),
  );
}

/// هل يسمح حد الائتمان بإضافة دين جديد؟
bool withinCreditLimit({
  required double currentDebt,
  required double newAmount,
  required double creditLimit,
}) {
  if (creditLimit <= 0) return true; // بلا حد
  return currentDebt + newAmount <= creditLimit + 0.0001;
}

/// تقييم الزبون بعد الطلب: متوسط النجوم ورضا مبسط.
class FeedbackSummary {
  const FeedbackSummary({required this.average, required this.count});

  final double average;
  final int count;

  bool get positive => average >= 4;
}

FeedbackSummary summarizeRatings(List<int> ratings) {
  final valid = ratings.where((r) => r >= 1 && r <= 5).toList();
  if (valid.isEmpty) return const FeedbackSummary(average: 0, count: 0);
  final sum = valid.fold<int>(0, (total, rating) => total + rating);
  return FeedbackSummary(average: round2(sum / valid.length), count: valid.length);
}
