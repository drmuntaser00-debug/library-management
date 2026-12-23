import '../../models/tenant_subscription.dart';

/// حالة الاشتراك المحسوبة من تاريخ الانتهاء.
enum SubscriptionHealth { lifetime, active, expiringSoon, grace, expired, cancelled }

/// نتيجة تقييم الاشتراك: الحالة وعدد الأيام المتبقية.
class SubscriptionStatusInfo {
  const SubscriptionStatusInfo({required this.health, this.daysLeft});

  final SubscriptionHealth health;
  final int? daysLeft;

  bool get isBlocked =>
      health == SubscriptionHealth.expired || health == SubscriptionHealth.cancelled;

  bool get needsWarning =>
      health == SubscriptionHealth.expiringSoon ||
      health == SubscriptionHealth.grace ||
      health == SubscriptionHealth.expired;
}

/// تقييم اشتراك المنصة: انتهى، في فترة سماح، قارب على الانتهاء، أو فعّال.
SubscriptionStatusInfo evaluateSubscription(
  TenantSubscription? subscription,
  DateTime now, {
  int warnDays = 14,
  int graceDays = 7,
}) {
  if (subscription == null) {
    return const SubscriptionStatusInfo(health: SubscriptionHealth.expired);
  }
  if (subscription.isCancelled) {
    return const SubscriptionStatusInfo(health: SubscriptionHealth.cancelled);
  }
  if (subscription.expiresAt == null) {
    return const SubscriptionStatusInfo(health: SubscriptionHealth.lifetime);
  }
  final today = DateTime(now.year, now.month, now.day);
  final end = DateTime(
    subscription.expiresAt!.year,
    subscription.expiresAt!.month,
    subscription.expiresAt!.day,
  );
  final daysLeft = end.difference(today).inDays;
  if (daysLeft >= 0) {
    if (daysLeft <= warnDays) {
      return SubscriptionStatusInfo(
        health: SubscriptionHealth.expiringSoon,
        daysLeft: daysLeft,
      );
    }
    return SubscriptionStatusInfo(health: SubscriptionHealth.active, daysLeft: daysLeft);
  }
  final overdue = -daysLeft;
  if (overdue <= graceDays) {
    return SubscriptionStatusInfo(health: SubscriptionHealth.grace, daysLeft: daysLeft);
  }
  return SubscriptionStatusInfo(health: SubscriptionHealth.expired, daysLeft: daysLeft);
}

/// حد الباقة: القيمة السالبة تعني غير محدود.
bool withinLimit(int current, int max) => max < 0 || current < max;

int remainingQuota(int current, int max) =>
    max < 0 ? -1 : (max - current < 0 ? 0 : max - current);

int daysBetweenDates(DateTime from, DateTime to) {
  final a = DateTime(from.year, from.month, from.day);
  final b = DateTime(to.year, to.month, to.day);
  return b.difference(a).inDays;
}
