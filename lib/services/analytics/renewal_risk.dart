import '../../models/models.dart';
import 'due_subscribers.dart' show daysUntil;

class RenewalRisk {
  const RenewalRisk({
    required this.subscriber,
    required this.score,
    required this.daysLeft,
  });

  final Subscriber subscriber;
  final int score;
  final int daysLeft;
}

/// درجة خطر عدم التجديد (0..100): قرب الانتهاء + الديون + الحالة.
int renewalRiskScore(Subscriber s, {DateTime? now}) {
  var score = 0;
  if (s.endDate == null) {
    score += 20;
  } else {
    final d = daysUntil(s.endDate, now: now);
    if (d <= 0) {
      score += 50;
    } else if (d <= 3) {
      score += 40;
    } else if (d <= 7) {
      score += 30;
    } else if (d <= 15) {
      score += 15;
    }
  }
  if (s.debts > 0) score += 20;
  if (s.subscriptionAmount > 0 && s.debts > s.subscriptionAmount) score += 10;
  if (s.status == 'expired') score += 10;
  if (s.status == 'pending') score += 5;
  return score > 100 ? 100 : score;
}

/// ترتيب المشتركين حسب خطر عدم التجديد.
List<RenewalRisk> rankRenewalRisk(
  List<Subscriber> subscribers, {
  DateTime? now,
  int limit = 10,
}) {
  final list = subscribers
      .map(
        (s) => RenewalRisk(
          subscriber: s,
          score: renewalRiskScore(s, now: now),
          daysLeft: s.endDate == null ? 0 : daysUntil(s.endDate, now: now),
        ),
      )
      .where((r) => r.score > 0)
      .toList()
    ..sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      return a.daysLeft.compareTo(b.daysLeft);
    });
  return list.take(limit).toList();
}
