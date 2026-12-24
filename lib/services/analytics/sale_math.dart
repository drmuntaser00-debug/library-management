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
///
/// [exemptLineTotals] بنود معفاة من الضريبة (قيمة كل بند بعد خصمه): تُستبعد
/// نسبتها من الوعاء الضريبي بعد توزيع الخصومات عليها بنفس النسبة. لو كانت
/// فارغة تبقى النتيجة كما هي تماماً (كل البنود خاضعة للضريبة).
SaleTotals computeSaleTotals({
  required Iterable<double> lineTotals,
  double discount = 0,
  double pointsDiscount = 0,
  double taxRate = 0,
  bool includeTax = true,
  double paidAmount = 0,
  Iterable<double> exemptLineTotals = const <double>[],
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
  final afterDiscounts = math.max(0.0, afterManual - safePoints);
  var exemptSum = 0.0;
  for (final v in exemptLineTotals) {
    if (v.isFinite && v > 0) exemptSum += v;
  }
  final clampedExempt = exemptSum > subtotal ? subtotal : exemptSum;
  final taxableShare = subtotal > 0
      ? ((subtotal - clampedExempt) / subtotal).clamp(0.0, 1.0).toDouble()
      : 1.0;
  final taxable = taxableShare >= 0.999999
      ? round2(afterDiscounts)
      : round2(afterDiscounts * taxableShare);
  final rate = includeTax && taxRate.isFinite && taxRate > 0 ? taxRate : 0.0;
  final tax = round2(taxable * rate / 100);
  // الإجمالي = الصافي بعد الخصومات + الضريبة (البنود المعفاة داخلة في الصافي
  // ولا ضريبة عليها). في حالة كل البنود خاضعة للضريبة تبقى المعادلة كما هي.
  final total = taxableShare >= 0.999999
      ? round2(taxable + tax)
      : round2(afterDiscounts + tax);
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
