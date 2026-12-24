import 'package:flutter/material.dart';

import '../../screens/backup_center_screen.dart';
import '../../screens/clients_screen.dart';
import '../../screens/debts_screen.dart';
import '../../screens/extras/cheques_installments_screen.dart';
import '../../screens/extras/license_alerts_screen.dart';
import '../../screens/extras/shifts_screen.dart';
import '../../screens/inventory_screen.dart';
import '../../screens/kitchen_display_screen.dart';
import '../../screens/notifications_screen.dart';
import '../../screens/tenant_subscription_screen.dart';
import '../../widgets/section_host.dart';

/// مفتاح الملاح الرئيسي: يستخدمه الضغط على إشعار النظام لفتح الشاشة المناسبة.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

/// الشاشة المرتبطة بحمولة الإشعار (اسم [ReminderTarget]).
Widget screenForNotificationPayload(String? payload) {
  switch (payload) {
    case 'debts':
      return const SectionHost(titleKey: 'nav_debts', child: DebtsScreen());
    case 'cheques':
      return const ChequesInstallmentsScreen();
    case 'inventory':
      return const SectionHost(titleKey: 'nav_inventory', child: InventoryScreen());
    case 'backup':
      return const SectionHost(titleKey: 'nav_backup', child: BackupCenterScreen());
    case 'subscription':
      return const SectionHost(titleKey: 'nav_subscription', child: TenantSubscriptionScreen());
    case 'licenses':
      return const LicenseAlertsScreen();
    case 'clients':
      return const SectionHost(titleKey: 'nav_clients', child: ClientsScreen());
    case 'shifts':
      return const ShiftsScreen();
    case 'kitchen':
      return const SectionHost(titleKey: 'nav_kitchen', child: KitchenDisplayScreen());
    default:
      return const NotificationsScreen(initialTab: 1);
  }
}

/// يفتح الشاشة المرتبطة بحمولة الإشعار إن كان الملاح جاهزاً.
bool handleNotificationPayload(String payload) {
  final navigator = appNavigatorKey.currentState;
  if (navigator == null) return false;
  navigator.push(
    MaterialPageRoute<void>(builder: (_) => screenForNotificationPayload(payload)),
  );
  return true;
}

/// يفتح وجهة تذكير داخل الشاشة الحالية (للقائمة الداخلية).
Future<void> openReminderTarget(BuildContext context, String? target) async {
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (_) => screenForNotificationPayload(target)),
  );
}
