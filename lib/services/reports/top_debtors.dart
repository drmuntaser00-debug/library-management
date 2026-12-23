import '../../models/models.dart';

/// مدين مع حصته من إجمالي الديون.
class TopDebtor {
  const TopDebtor({required this.subscriber, required this.debt, required this.sharePercent});

  final Subscriber subscriber;
  final double debt;
  final double sharePercent;
}

/// أكبر [limit] مدين مرتبين بقيمة الدين مع نسبة كل واحد من الإجمالي.
List<TopDebtor> topDebtors(List<Subscriber> subscribers, {int limit = 10}) {
  final debtors = subscribers.where((s) => s.debts > 0).toList()
    ..sort((a, b) => b.debts.compareTo(a.debts));
  var total = 0.0;
  for (final subscriber in debtors) {
    total += subscriber.debts;
  }
  final result = <TopDebtor>[];
  for (final subscriber in debtors.take(limit)) {
    result.add(
      TopDebtor(
        subscriber: subscriber,
        debt: subscriber.debts,
        sharePercent: total > 0 ? (subscriber.debts / total) * 100 : 0,
      ),
    );
  }
  return result;
}
