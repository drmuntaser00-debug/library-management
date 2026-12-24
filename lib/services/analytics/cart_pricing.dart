import 'dart:math' as math;

import 'money_math.dart';
import 'sale_math.dart';

/// مدخلات بند في سلة نقطة البيع لحساب خصمه وصافي قيمته.
///
/// خصم البند = نسبة (0..100) على إجمالي البند + مبلغ ثابت، والمجموع لا يتجاوز
/// قيمة البند أبداً (فلا يصبح البند سالباً).
class CartLineInput {
  const CartLineInput({
    required this.quantity,
    required this.unitPrice,
    this.percentDiscount = 0,
    this.amountDiscount = 0,
    this.taxExempt = false,
  });

  final double quantity;
  final double unitPrice;
  final double percentDiscount;
  final double amountDiscount;
  final bool taxExempt;

  /// إجمالي البند قبل خصمه.
  double get gross => round2(math.max(0.0, quantity) * math.max(0.0, unitPrice));

  /// قيمة خصم البند (مقربة لخانتين).
  double get discount => lineDiscountAmount(
        quantity: quantity,
        unitPrice: unitPrice,
        percent: percentDiscount,
        amount: amountDiscount,
      );

  /// صافي البند بعد خصمه.
  double get net => round2(math.max(0.0, gross - discount));
}

/// خصم بند واحد: نسبة على الإجمالي ثم مبلغ ثابت، والمجموع لا يتجاوز قيمة البند.
double lineDiscountAmount({
  required double quantity,
  required double unitPrice,
  double percent = 0,
  double amount = 0,
}) {
  final gross = round2(math.max(0.0, quantity) * math.max(0.0, unitPrice));
  if (gross <= 0) return 0;
  final pct = percent.isFinite ? percent.clamp(0.0, 100.0).toDouble() : 0.0;
  final fixed = amount.isFinite && amount > 0 ? amount : 0.0;
  final raw = gross * pct / 100 + fixed;
  if (raw <= 0) return 0;
  return round2(math.min(gross, raw));
}

/// صافي قيمة بند بعد خصم النسبة والمبلغ.
double lineNetTotal({
  required double quantity,
  required double unitPrice,
  double percent = 0,
  double amount = 0,
}) {
  final gross = round2(math.max(0.0, quantity) * math.max(0.0, unitPrice));
  final discount = lineDiscountAmount(
    quantity: quantity,
    unitPrice: unitPrice,
    percent: percent,
    amount: amount,
  );
  return round2(math.max(0.0, gross - discount));
}

/// نتيجة تسعير السلة كاملة: الإجماليات + مجموع خصومات البنود.
class CartQuote {
  const CartQuote({
    required this.totals,
    required this.lineDiscountTotal,
    required this.subtotalBeforeLineDiscounts,
  });

  final SaleTotals totals;
  final double lineDiscountTotal;

  /// مجموع البنود قبل خصومات البنود.
  final double subtotalBeforeLineDiscounts;
}

/// يحسب إجماليات السلة بنفس قواعد [computeSaleTotals] مع خصومات البنود
/// وإعفاء الضريبة لكل بند على حدة:
/// - صافي كل بند (بعد خصمه) يدخل في المجموع الفرعي.
/// - خصم الفاتورة ثم خصم النقاط يُطبّقان على الصافي.
/// - الضريبة تُحسب على البنود الخاضعة فقط (بنسبة حصتها من الصافي بعد الخصومات).
CartQuote computeCartQuote({
  required Iterable<CartLineInput> lines,
  double invoiceDiscount = 0,
  double pointsDiscount = 0,
  double taxRate = 0,
  bool includeTax = true,
  double paidAmount = 0,
}) {
  final nets = <double>[];
  final exemptNets = <double>[];
  var grossSum = 0.0;
  var lineDiscounts = 0.0;
  for (final line in lines) {
    final gross = line.gross;
    final net = line.net;
    grossSum += gross;
    lineDiscounts += gross - net;
    nets.add(net);
    if (line.taxExempt) exemptNets.add(net);
  }
  final totals = computeSaleTotals(
    lineTotals: nets,
    discount: invoiceDiscount,
    pointsDiscount: pointsDiscount,
    taxRate: taxRate,
    includeTax: includeTax,
    paidAmount: paidAmount,
    exemptLineTotals: exemptNets,
  );
  return CartQuote(
    totals: totals,
    lineDiscountTotal: round2(lineDiscounts),
    subtotalBeforeLineDiscounts: round2(grossSum),
  );
}

/// أقصى كمية يمكن إضافتها من منتج متاح مخزونه [available] وبكمية [inCart] في السلة.
double maxAddableQuantity({required double available, double inCart = 0}) {
  final remaining = available - inCart;
  return remaining > 0 ? remaining : 0.0;
}

/// هل يمكن تعيين الكمية [requested] للبند والرصيد المتاح [available]؟
/// (الكمية صفر أو أقل يعني إزالة البند، وهي مسموحة دائماً.)
bool canSetCartQuantity(double requested, double available) {
  if (requested <= 0) return true;
  return requested <= available + 0.000001;
}

/// يضبط الكمية المطلوبة على ألا تتجاوز المخزون: يرجع الكمية، أو null لو
/// الطلب تجاوز المتاح (فلا يتجاوز السلة أبداً رصيد المخزون).
double? clampCartQuantity({required double requested, required double available}) {
  if (requested <= 0) return 0;
  if (requested > available + 0.000001) return null;
  return requested;
}
