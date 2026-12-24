import '../../models/models.dart';

class DueSubscriber {
  const DueSubscriber({required this.subscriber, required this.daysLeft});
  final Subscriber subscriber;
  final int daysLeft;
  bool get isOverdue => daysLeft < 0;
}

/// عدد الأيام المتبقية حتى تاريخ (سلبي إذا انتهى).
int daysUntil(DateTime? endDate, {DateTime? now}) {
  if (endDate == null) return 0;
  final ref = now ?? DateTime.now();
  final today = DateTime(ref.year, ref.month, ref.day);
  final end = DateTime(endDate.year, endDate.month, endDate.day);
  return end.difference(today).inDays;
}

/// المشتركون النشطون الذين تنتهي اشتراكاتهم خلال [withinDays] يوماً.
List<DueSubscriber> subscribersDueSoon(
  List<Subscriber> subscribers, {
  int withinDays = 7,
  DateTime? now,
  bool includeOverdue = true,
}) {
  final result = <DueSubscriber>[];
  for (final s in subscribers) {
    if (s.status != 'active' || s.endDate == null) continue;
    final d = daysUntil(s.endDate, now: now);
    if (d > withinDays) continue;
    if (!includeOverdue && d < 0) continue;
    result.add(DueSubscriber(subscriber: s, daysLeft: d));
  }
  result.sort((a, b) => a.daysLeft.compareTo(b.daysLeft));
  return result;
}

int countActiveSubscribers(List<Subscriber> subscribers) {
  var count = 0;
  for (final s in subscribers) {
    if (s.status == 'active') count++;
  }
  return count;
}
