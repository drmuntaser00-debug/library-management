import 'dart:math' as math;

import 'money_math.dart';

/// نتيجة حساب فاتورة كاملة (مقربة لخانتين عشريتين).
class SaleTotals {
  const SaleTotals({
    required this.subtotal,
    required this.discount,
    required this.pointsDiscount,
    required this.taxableBase,
    required this.taxAmount,
    required this.total,
    required this.paidAmount,
    required this.remainingAmount,
    required this.change,
  });

  final double subtotal;
  final double discount;
  final double pointsDiscount;
  final double taxableBase;
  final double taxAmount;
  final double total;
  final double paidAmount;
  final double remainingAmount;
  final double change;
}

/// مجموع البنود ← خصم يدوي (≤ المجموع) ← خصم نقاط (≤ المتبقي) ← ضريبة على
/// الصافي ← الإجمالي ← المدفوع (لا يتجاوز الإجمالي) والمتبقي والفكة.
SaleTotals computeSaleTotals({
  required Iterable<double> lineTotals,
  double discount = 0,
  double pointsDiscount = 0,
  double taxRate = 0,
  bool includeTax = true,
  double paidAmount = 0,
}) {
  var sum = 0.0;
  for (final v in lineTotals) {
    if (v.isFinite && v > 0) sum += v;
  }
  final subtotal = round2(sum);
  final safeManual = discount.isFinite && discount > 0 ? math.min(discount, subtotal) : 0.0;
  final afterManual = subtotal - safeManual;
  final safePoints = pointsDiscount.isFinite && pointsDiscount > 0
      ? math.min(pointsDiscount, afterManual)
      : 0.0;
  final taxable = round2(math.max(0.0, afterManual - safePoints));
  final rate = includeTax && taxRate.isFinite && taxRate > 0 ? taxRate : 0.0;
  final tax = round2(taxable * rate / 100);
  final total = round2(taxable + tax);
  final rawPaid = paidAmount.isFinite && paidAmount > 0 ? paidAmount : 0.0;
  final paid = round2(math.min(rawPaid, total));
  final remaining = round2(math.max(0.0, total - paid));
  final change = round2(math.max(0.0, rawPaid - total));
  return SaleTotals(
    subtotal: subtotal,
    discount: round2(safeManual),
    pointsDiscount: round2(safePoints),
    taxableBase: taxable,
    taxAmount: tax,
    total: total,
    paidAmount: paid,
    remainingAmount: remaining,
    change: change,
  );
}
