import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/services/notifications/notification_center.dart';

void main() {
  group('notification ids and unread badge', () {
    test('id is stable for the same notification regardless of arg order', () {
      const a = AppNotification(
        kind: NotificationKind.lowStock,
        severity: NotificationSeverity.info,
        titleKey: 't',
        bodyKey: 'b',
        args: <String, Object>{'count': 3, 'name': 'شاي'},
      );
      const b = AppNotification(
        kind: NotificationKind.lowStock,
        severity: NotificationSeverity.info,
        titleKey: 't2',
        bodyKey: 'b2',
        args: <String, Object>{'name': 'شاي', 'count': 3},
      );
      expect(notificationId(a), notificationId(b));
    });

    test('ids differ when the data changes so the badge moves', () {
      const a = AppNotification(
        kind: NotificationKind.outOfStock,
        severity: NotificationSeverity.warning,
        titleKey: 't',
        bodyKey: 'b',
        args: <String, Object>{'count': 1},
      );
      const b = AppNotification(
        kind: NotificationKind.outOfStock,
        severity: NotificationSeverity.warning,
        titleKey: 't',
        bodyKey: 'b',
        args: <String, Object>{'count': 2},
      );
      expect(notificationId(a), isNot(notificationId(b)));
    });

    test('unread count counts every notification the user has not seen', () {
      const items = <AppNotification>[
        AppNotification(
          kind: NotificationKind.lowStock,
          severity: NotificationSeverity.info,
          titleKey: 't',
          bodyKey: 'b',
          args: <String, Object>{'count': 1},
        ),
        AppNotification(
          kind: NotificationKind.outOfStock,
          severity: NotificationSeverity.warning,
          titleKey: 't',
          bodyKey: 'b',
          args: <String, Object>{'count': 4},
        ),
      ];
      expect(unreadNotificationCount(items, <String>{}), 2);
      expect(unreadNotificationCount(items, <String>{notificationId(items.first)}), 1);
      expect(
        unreadNotificationCount(
          items,
          <String>{notificationId(items.first), notificationId(items.last)},
        ),
        0,
      );
    });

    test('urgent count keeps warnings and dangers only', () {
      const items = <AppNotification>[
        AppNotification(
          kind: NotificationKind.lowStock,
          severity: NotificationSeverity.info,
          titleKey: 't',
          bodyKey: 'b',
        ),
        AppNotification(
          kind: NotificationKind.subscriptionExpired,
          severity: NotificationSeverity.danger,
          titleKey: 't',
          bodyKey: 'b',
        ),
      ];
      expect(urgentNotificationCount(items), 1);
    });
  });
}
