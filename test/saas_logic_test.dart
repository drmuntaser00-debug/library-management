import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/models/models.dart';
import 'package:library_management/navigation/home_section.dart';
import 'package:library_management/services/contact/contact_links.dart';
import 'package:library_management/services/licensing/subscription_policy.dart';
import 'package:library_management/services/loyalty/loyalty_rules.dart';
import 'package:library_management/services/notifications/notification_center.dart';
import 'package:library_management/services/security/permissions.dart';

User _user(UserRole role, {bool active = true}) => User(
      id: 1,
      username: 'u',
      passwordHash: 'h',
      passwordSalt: 's',
      role: role,
      isActive: active,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

TenantSubscription _sub({
  String plan = 'pro',
  DateTime? expiresAt,
  String status = 'active',
  int maxUsers = 10,
}) =>
    TenantSubscription(
      id: 1,
      planCode: plan,
      planName: plan,
      startsAt: DateTime(2026, 1, 1),
      expiresAt: expiresAt,
      maxUsers: maxUsers,
      maxBranches: -1,
      maxProducts: -1,
      maxSubscribers: -1,
      status: status,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

void main() {
  group('permissions', () {
    test('super admin has every permission incl. manageUsers', () {
      expect(can(_user(UserRole.superAdmin), AppPermission.manageUsers), isTrue);
      expect(permissionsForRole(UserRole.superAdmin).length, AppPermission.values.length);
    });

    test('admin has everything except managing users', () {
      final admin = _user(UserRole.admin);
      expect(can(admin, AppPermission.manageUsers), isFalse);
      expect(can(admin, AppPermission.managePurchases), isTrue);
      expect(can(admin, AppPermission.viewAudit), isTrue);
      expect(can(admin, AppPermission.manageSubscription), isTrue);
    });

    test('employee is limited to daily operations', () {
      final employee = _user(UserRole.employee);
      expect(can(employee, AppPermission.manageSales), isTrue);
      expect(can(employee, AppPermission.viewKitchen), isTrue);
      expect(can(employee, AppPermission.viewReports), isFalse);
      expect(can(employee, AppPermission.manageSettings), isFalse);
      expect(can(employee, AppPermission.viewAudit), isFalse);
      expect(can(employee, AppPermission.managePurchases), isFalse);
    });

    test('inactive or missing user has no permissions', () {
      expect(can(_user(UserRole.admin, active: false), AppPermission.viewDashboard), isFalse);
      expect(can(null, AppPermission.viewDashboard), isFalse);
    });

    test('every home section maps to a permission', () {
      for (final section in HomeSection.values) {
        expect(permissionForSection(section), isA<AppPermission>());
      }
    });
  });

  group('subscription policy', () {
    final now = DateTime(2026, 6, 10);

    test('null or lifetime subscription', () {
      expect(evaluateSubscription(null, now).health, SubscriptionHealth.expired);
      expect(
        evaluateSubscription(_sub(expiresAt: null), now).health,
        SubscriptionHealth.lifetime,
      );
    });

    test('active, expiring soon, grace and expired', () {
      expect(
        evaluateSubscription(_sub(expiresAt: DateTime(2026, 8, 1)), now).health,
        SubscriptionHealth.active,
      );
      final soon = evaluateSubscription(_sub(expiresAt: DateTime(2026, 6, 20)), now);
      expect(soon.health, SubscriptionHealth.expiringSoon);
      expect(soon.daysLeft, 10);
      final grace = evaluateSubscription(_sub(expiresAt: DateTime(2026, 6, 6)), now);
      expect(grace.health, SubscriptionHealth.grace);
      expect(grace.daysLeft, -4);
      final expired = evaluateSubscription(_sub(expiresAt: DateTime(2026, 5, 1)), now);
      expect(expired.health, SubscriptionHealth.expired);
      expect(expired.isBlocked, isTrue);
      expect(evaluateSubscription(_sub(status: 'cancelled'), now).isBlocked, isTrue);
    });

    test('limits treat negative max as unlimited', () {
      expect(withinLimit(5, 3), isFalse);
      expect(withinLimit(2, 3), isTrue);
      expect(withinLimit(999, -1), isTrue);
      expect(remainingQuota(2, 5), 3);
      expect(remainingQuota(9, 5), 0);
      expect(remainingQuota(1, -1), -1);
    });
  });

  group('loyalty rules', () {
    const rules = LoyaltyRules(enabled: true, earnRate: 0.05, pointValue: 1.5, maxRedeemPercent: 50);

    test('earn points floor the result and respect enabled flag', () {
      expect(rules.earnPoints(100), 5);
      expect(rules.earnPoints(39), 1);
      expect(rules.earnPoints(10), 0);
      expect(rules.earnPoints(-5), 0);
      expect(const LoyaltyRules(enabled: false).earnPoints(100), 0);
    });

    test('redeem is capped by invoice percent and by balance', () {
      expect(rules.maxRedeemDiscount(200), 100);
      expect(rules.maxRedeemPoints(amount: 200, availablePoints: 100), 66);
      expect(rules.maxRedeemPoints(amount: 200, availablePoints: 10), 10);
      expect(rules.maxRedeemPoints(amount: 100, availablePoints: 0), 0);
      expect(rules.discountForPoints(66, amount: 200), 99);
    });

    test('reads settings with defaults', () {
      final parsed = LoyaltyRules.fromSettings(<String, String>{
        'loyalty_enabled': '0',
        'loyalty_earn_rate': 'abc',
        'loyalty_point_value': '2',
        'loyalty_max_redeem_percent': '150',
      });
      expect(parsed.enabled, isFalse);
      expect(parsed.earnRate, LoyaltyRules.defaults.earnRate);
      expect(parsed.pointValue, 2);
      expect(parsed.maxRedeemPercent, 100);
    });
  });

  group('contact links', () {
    test('builds tel and whatsapp uris from local numbers', () {
      expect(telUri('010 1234 5678'), 'tel:01012345678');
      expect(telUri('+20 101 234 5678'), 'tel:+201012345678');
      expect(whatsappUri('01012345678'), 'https://wa.me/201012345678');
      expect(whatsappUri('00201012345678'), 'https://wa.me/201012345678');
      expect(whatsappUri('201012345678'), 'https://wa.me/201012345678');
      expect(whatsappUri('  '), isNull);
      expect(telUri(null), isNull);
      expect(digitsOnly('٠١٠١٢٣٤٥٦٧٨'), '01012345678');
    });
  });

  group('notifications', () {
    final now = DateTime(2026, 6, 10, 12);

    test('backup overdue when never or older than interval', () {
      expect(backupIsOverdue(null, now), isTrue);
      expect(backupIsOverdue(now.subtract(const Duration(days: 3)), now), isFalse);
      expect(backupIsOverdue(now.subtract(const Duration(days: 8)), now), isTrue);
    });

    test('builds and sorts notifications by severity', () {
      final items = buildNotifications(
        NotificationInputs(
          now: now,
          lastBackupAt: now.subtract(const Duration(days: 10)),
          subscription: _sub(expiresAt: DateTime(2026, 6, 1)),
          subscribersExpiring: 2,
          lowStock: 4,
          outOfStock: 1,
          expiringBatches: 0,
          activeOrders: 3,
        ),
      );
      expect(items.first.severity, NotificationSeverity.danger);
      expect(items.any((n) => n.kind == NotificationKind.subscriptionExpired), isTrue);
      expect(items.any((n) => n.kind == NotificationKind.backupOverdue), isTrue);
      expect(items.any((n) => n.kind == NotificationKind.expiringBatches), isFalse);
      expect(items.last.severity, NotificationSeverity.info);
      expect(urgentNotificationCount(items), greaterThan(0));
    });

    test('quiet when everything is fine', () {
      final items = buildNotifications(
        NotificationInputs(
          now: now,
          lastBackupAt: now.subtract(const Duration(days: 1)),
          subscription: _sub(expiresAt: null),
        ),
      );
      expect(items, isEmpty);
      expect(urgentNotificationCount(items), 0);
    });
  });
}
