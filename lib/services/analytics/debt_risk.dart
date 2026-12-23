import '../../models/models.dart';
import 'due_subscribers.dart' show daysUntil;

class DebtRisk {
  const DebtRisk({
    required this.subscriber,
    required this.score,
    required this.overdueDays,
  });

  final Subscriber subscriber;
  final int score;
  final int overdueDays;
}

/// درجة خطر التحصيل (0..100): نسبة الدين من قيمة الاشتراك + مدة التأخر.
int debtRiskScore(Subscriber s, {DateTime? now}) {
  if (s.debts <= 0) return 0;
  final base = s.subscriptionAmount > 0 ? s.subscriptionAmount : 1.0;
  var ratio = s.debts / base;
  if (ratio > 3) ratio = 3;
  var score = ratio * 20; // حتى 60
  final since = s.lastPaymentDate ?? s.registrationDate;
  final overdue = daysUntil(since, now: now); // سلبي = مضى أيام
  final overdueDays = overdue < 0 ? -overdue : 0;
  final overdueScore = overdueDays / 2.0;
  score += overdueScore > 40 ? 40 : overdueScore;
  final rounded = score.round();
  return rounded > 100 ? 100 : rounded;
}

/// ترتيب المدينين حسب أولوية التحصيل.
List<DebtRisk> rankDebtRisk(
  List<Subscriber> subscribers, {
  DateTime? now,
  int? limit,
}) {
  final list = subscribers
      .where((s) => s.debts > 0)
      .map((s) {
        final since = s.lastPaymentDate ?? s.registrationDate;
        final overdue = daysUntil(since, now: now);
        return DebtRisk(
          subscriber: s,
          score: debtRiskScore(s, now: now),
          overdueDays: overdue < 0 ? -overdue : 0,
        );
      })
      .toList()
    ..sort((a, b) => b.score.compareTo(a.score));
  return limit == null ? list : list.take(limit).toList();
}
