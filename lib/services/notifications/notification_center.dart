import '../../models/tenant_subscription.dart';
import '../../navigation/home_section.dart';
import '../licensing/subscription_policy.dart';

enum NotificationKind {
  backupOverdue,
  subscriptionExpired,
  subscriptionExpiring,
  subscribersExpiring,
  outOfStock,
  lowStock,
  expiringBatches,
  activeOrders,
}

enum NotificationSeverity { info, warning, danger }

class AppNotification {
  const AppNotification({
    required this.kind,
    required this.severity,
    required this.titleKey,
    required this.bodyKey,
    this.args = const <String, Object>{},
    this.section,
  });

  final NotificationKind kind;
  final NotificationSeverity severity;
  final String titleKey;
  final String bodyKey;
  final Map<String, Object> args;
  final HomeSection? section;
}

/// معرّف ثابت للتنبيه من نوعه وقيمه (لتتبع المقروء/غير المقروء).
String notificationId(AppNotification n) {
  final keys = n.args.keys.toList()..sort();
  final args = keys.map((k) => '$k=${n.args[k]}').join('&');
  return '${n.kind.name}|${n.severity.name}|$args';
}

/// عدد التنبيهات غير المقروءة (كل الأنواع) لحساب شارة الأيقونة.
int unreadNotificationCount(List<AppNotification> items, Set<String> seenIds) =>
    items.where((n) => !seenIds.contains(notificationId(n))).length;

class NotificationInputs {
  const NotificationInputs({
    required this.now,
    this.lastBackupAt,
    this.backupIntervalDays = 7,
    this.subscription,
    this.subscribersExpiring = 0,
    this.lowStock = 0,
    this.outOfStock = 0,
    this.expiringBatches = 0,
    this.activeOrders = 0,
  });

  final DateTime now;
  final DateTime? lastBackupAt;
  final int backupIntervalDays;
  final TenantSubscription? subscription;
  final int subscribersExpiring;
  final int lowStock;
  final int outOfStock;
  final int expiringBatches;
  final int activeOrders;
}

bool backupIsOverdue(DateTime? lastBackupAt, DateTime now, {int intervalDays = 7}) {
  if (lastBackupAt == null) return true;
  return now.difference(lastBackupAt).inDays >= intervalDays;
}

List<AppNotification> buildNotifications(NotificationInputs input) {
  final items = <AppNotification>[];
  final now = input.now;

  if (backupIsOverdue(input.lastBackupAt, now, intervalDays: input.backupIntervalDays)) {
    final days = input.lastBackupAt == null ? 0 : now.difference(input.lastBackupAt!).inDays;
    items.add(
      AppNotification(
        kind: NotificationKind.backupOverdue,
        severity: NotificationSeverity.warning,
        titleKey: 'notif_backup_title',
        bodyKey: input.lastBackupAt == null ? 'notif_backup_never' : 'notif_backup_overdue',
        args: <String, Object>{'days': days},
        section: HomeSection.backup,
      ),
    );
  }

  final sub = input.subscription;
  if (sub != null) {
    final status = evaluateSubscription(sub, now);
    if (status.health == SubscriptionHealth.expired) {
      items.add(
        AppNotification(
          kind: NotificationKind.subscriptionExpired,
          severity: NotificationSeverity.danger,
          titleKey: 'notif_subscription_title',
          bodyKey: 'notif_subscription_expired',
          args: <String, Object>{'plan': sub.planName},
          section: HomeSection.subscription,
        ),
      );
    } else if (status.health == SubscriptionHealth.grace ||
        status.health == SubscriptionHealth.expiringSoon) {
      items.add(
        AppNotification(
          kind: NotificationKind.subscriptionExpiring,
          severity: status.health == SubscriptionHealth.grace
              ? NotificationSeverity.danger
              : NotificationSeverity.warning,
          titleKey: 'notif_subscription_title',
          bodyKey: status.health == SubscriptionHealth.grace
              ? 'notif_subscription_grace'
              : 'notif_subscription_expiring',
          args: <String, Object>{
            'plan': sub.planName,
            'days': status.daysLeft!.abs(),
          },
          section: HomeSection.subscription,
        ),
      );
    }
  }

  if (input.subscribersExpiring > 0) {
    items.add(
      AppNotification(
        kind: NotificationKind.subscribersExpiring,
        severity: NotificationSeverity.warning,
        titleKey: 'notif_subscribers_title',
        bodyKey: 'notif_subscribers_expiring',
        args: <String, Object>{'count': input.subscribersExpiring},
        section: HomeSection.clients,
      ),
    );
  }

  if (input.outOfStock > 0) {
    items.add(
      AppNotification(
        kind: NotificationKind.outOfStock,
        severity: NotificationSeverity.warning,
        titleKey: 'notif_stock_title',
        bodyKey: 'notif_out_of_stock',
        args: <String, Object>{'count': input.outOfStock},
        section: HomeSection.inventory,
      ),
    );
  }
  if (input.lowStock > 0) {
    items.add(
      AppNotification(
        kind: NotificationKind.lowStock,
        severity: NotificationSeverity.info,
        titleKey: 'notif_stock_title',
        bodyKey: 'notif_low_stock',
        args: <String, Object>{'count': input.lowStock},
        section: HomeSection.inventory,
      ),
    );
  }
  if (input.expiringBatches > 0) {
    items.add(
      AppNotification(
        kind: NotificationKind.expiringBatches,
        severity: NotificationSeverity.warning,
        titleKey: 'notif_batches_title',
        bodyKey: 'notif_batches_expiring',
        args: <String, Object>{'count': input.expiringBatches},
        section: HomeSection.inventory,
      ),
    );
  }
  if (input.activeOrders > 0) {
    items.add(
      AppNotification(
        kind: NotificationKind.activeOrders,
        severity: NotificationSeverity.info,
        titleKey: 'notif_orders_title',
        bodyKey: 'notif_orders_active',
        args: <String, Object>{'count': input.activeOrders},
        section: HomeSection.kitchen,
      ),
    );
  }

  items.sort((a, b) => _rank(b.severity).compareTo(_rank(a.severity)));
  return items;
}

int _rank(NotificationSeverity severity) {
  switch (severity) {
    case NotificationSeverity.danger:
      return 2;
    case NotificationSeverity.warning:
      return 1;
    case NotificationSeverity.info:
      return 0;
  }
}

/// عدد التنبيهات المهمة (تحذير وخطر فقط).
int urgentNotificationCount(List<AppNotification> items) =>
    items.where((n) => n.severity != NotificationSeverity.info).length;
