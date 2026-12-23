/// قواعد برنامج ولاء العملاء: كسب النقاط واستبدالها.
class LoyaltyRules {
  const LoyaltyRules({
    this.enabled = true,
    this.earnRate = 0.05,
    this.pointValue = 1.0,
    this.maxRedeemPercent = 50,
  });

  /// هل البرنامج مفعل؟
  final bool enabled;

  /// عدد النقاط المكتسبة لكل وحدة عملة (0.05 = نقطة لكل 20 جنيه).
  final double earnRate;

  /// قيمة النقطة الواحدة بالعملة عند الاستبدال.
  final double pointValue;

  /// أقصى نسبة من الفاتورة يمكن دفعها بالنقاط (0..100).
  final double maxRedeemPercent;

  static const LoyaltyRules defaults = LoyaltyRules();

  factory LoyaltyRules.fromSettings(Map<String, String> settings) {
    double readDouble(String key, double fallback) {
      final parsed = double.tryParse(settings[key] ?? '');
      return parsed == null || parsed < 0 ? fallback : parsed;
    }

    final enabled = (settings['loyalty_enabled'] ?? '1') != '0';
    final rate = readDouble('loyalty_earn_rate', defaults.earnRate);
    final value = readDouble('loyalty_point_value', defaults.pointValue);
    final pct = readDouble('loyalty_max_redeem_percent', defaults.maxRedeemPercent)
        .clamp(0.0, 100.0);
    return LoyaltyRules(
      enabled: enabled,
      earnRate: rate,
      pointValue: value <= 0 ? defaults.pointValue : value,
      maxRedeemPercent: pct.toDouble(),
    );
  }

  /// النقاط المكتسبة من إجمالي فاتورة (عدد صحيح لأسفل).
  int earnPoints(double saleTotal) {
    if (!enabled || saleTotal <= 0 || earnRate <= 0) return 0;
    return (saleTotal * earnRate).floor();
  }

  /// قيمة نقاط بالعملة.
  double pointsValue(num points) {
    if (points <= 0) return 0;
    return points * pointValue;
  }

  /// أقصى خصم مسموح به من النقاط على مبلغ معين.
  double maxRedeemDiscount(double amount) {
    if (!enabled || amount <= 0) return 0;
    return (amount * maxRedeemPercent / 100).clamp(0, amount).toDouble();
  }

  /// أقصى عدد نقاط يمكن استبدالها على مبلغ معين مع الرصيد المتاح.
  int maxRedeemPoints({required double amount, required num availablePoints}) {
    if (!enabled || availablePoints < 1 || pointValue <= 0) return 0;
    final maxDiscount = maxRedeemDiscount(amount);
    final byDiscount = (maxDiscount / pointValue).floor();
    final byBalance = availablePoints.floor();
    return byDiscount < byBalance ? byDiscount : byBalance;
  }

  /// خصم مقابل عدد نقاط (لا يتجاوز الحد المسموح).
  double discountForPoints(int points, {required double amount}) {
    if (points <= 0) return 0;
    final value = pointsValue(points);
    final cap = maxRedeemDiscount(amount);
    return value > cap ? cap : value;
  }
}
