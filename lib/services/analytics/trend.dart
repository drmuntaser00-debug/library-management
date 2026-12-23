import 'money_math.dart';

enum TrendDirection { up, down, flat }

/// تغير قيمة بين فترة حاضرة وفترة سابقة.
class GrowthTrend {
  const GrowthTrend({required this.current, required this.previous});

  final double current;
  final double previous;

  double get delta => round2(current - previous);

  double get percent {
    if (previous == 0) return current > 0 ? 100 : 0;
    return round2(((current - previous) / previous) * 100);
  }

  TrendDirection get direction {
    if (delta > 0) return TrendDirection.up;
    if (delta < 0) return TrendDirection.down;
    return TrendDirection.flat;
  }

  bool get isUp => direction == TrendDirection.up;
  bool get isDown => direction == TrendDirection.down;
}
