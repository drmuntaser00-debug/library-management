import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/database/app_database.dart';
import '../data/repositories/order_repository.dart';
import '../data/repositories/reminder_repository.dart';
import '../data/repositories/product_batch_repository.dart';
import '../data/repositories/product_repository.dart';
import '../data/repositories/subscriber_repository.dart';
import '../data/repositories/tenant_subscription_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/saas_strings.dart';
import '../screens/notifications_screen.dart';
import '../services/backup/backup_service.dart';
import '../services/notifications/notification_center.dart';
import '../services/notifications/notification_loader.dart';
import '../services/notifications/notification_read_store.dart';
import '../state/app_settings_state.dart';
import '../state/branch_state.dart';
import '../state/live_refresh.dart';
import '../theme/app_colors.dart';

/// أيقونة التنبيهات مع شارة بعدد التنبيهات غير المقروءة (تتحدث لحظياً).
class NotificationsButton extends StatefulWidget {
  const NotificationsButton({super.key});

  @override
  State<NotificationsButton> createState() => _NotificationsButtonState();
}

class _NotificationsButtonState extends State<NotificationsButton>
    with LiveRefresh<NotificationsButton> {
  int _count = 0;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    startLiveRefresh();
    _load();
  }

  @override
  void dispose() {
    stopLiveRefresh();
    super.dispose();
  }

  @override
  void onLiveDataChanged() => _load();

  Future<void> _load() async {
    if (_loading || !mounted) return;
    _loading = true;
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final tracksExpiry = context.read<AppSettingsState>().business.tracksExpiry;
      final loader = NotificationLoader(
        backupService: context.read<BackupService>(),
        tenantSubscriptionRepository: context.read<TenantSubscriptionRepository>(),
        subscriberRepository: context.read<SubscriberRepository>(),
        productRepository: context.read<ProductRepository>(),
        productBatchRepository: context.read<ProductBatchRepository>(),
        orderRepository: context.read<OrderRepository>(),
      );
      final database = context.read<AppDatabase>();
      final items = await loader.load(branchId: branchId, tracksExpiry: tracksExpiry);
      final seen = await NotificationReadStore.instance.seenIds();
      var historyUnread = 0;
      try {
        historyUnread = await ReminderRepository(database).unreadHistoryCount();
      } catch (_) {
        historyUnread = 0;
      }
      if (!mounted) return;
      setState(() => _count = unreadNotificationCount(items, seen) + historyUnread);
    } catch (_) {
      if (mounted) setState(() => _count = 0);
    } finally {
      _loading = false;
    }
  }

  Future<void> _open() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const NotificationsScreen()),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final label = _count > 99 ? '99+' : '$_count';
    return IconButton(
      tooltip: saasText(strings, 'notifications_title'),
      onPressed: _open,
      icon: Badge(
        isLabelVisible: _count > 0,
        backgroundColor: colors.danger,
        textColor: Colors.white,
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
        child: const Icon(Icons.notifications_none),
      ),
    );
  }
}
