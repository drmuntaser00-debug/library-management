/// حسابات نقدية آمنة.
double round2(num value) => value.toDouble() * 100 == 0
    ? 0
    : (value.toDouble() * 100).roundToDouble() / 100;

/// قسمة آمنة تعيد 0 بدل القسمة على صفر.
double safeDivide(double numerator, double denominator) {
  if (denominator == 0) return 0;
  return numerator / denominator;
}

double percentOf(double value, double percent) => value * percent / 100;

double sumAll(Iterable<double> values) {
  var total = 0.0;
  for (final v in values) {
    total += v;
  }
  return total;
}
