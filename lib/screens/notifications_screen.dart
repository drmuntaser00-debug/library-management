import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/order_repository.dart';
import '../data/repositories/product_batch_repository.dart';
import '../data/repositories/product_repository.dart';
import '../data/repositories/subscriber_repository.dart';
import '../data/repositories/tenant_subscription_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/saas_strings.dart';
import '../navigation/home_section.dart';
import '../services/backup/backup_service.dart';
import '../services/notifications/notification_center.dart';
import '../services/notifications/notification_loader.dart';
import '../services/notifications/notification_read_store.dart';
import '../state/app_settings_state.dart';
import '../state/branch_state.dart';
import '../state/live_refresh.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_card.dart';
import '../widgets/empty_state.dart';
import '../widgets/loading_state.dart';
import 'backup_center_screen.dart';
import 'clients_screen.dart';
import 'inventory_screen.dart';
import 'kitchen_display_screen.dart';
import 'tenant_subscription_screen.dart';

/// مركز التنبيهات: كل ما يحتاج انتباه صاحب النشاط في مكان واحد.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen>
    with LiveRefresh<NotificationsScreen> {
  bool _loading = true;
  List<AppNotification> _items = <AppNotification>[];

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
  void onLiveDataChanged() => _load(silent: true);

  Future<void> _load({bool silent = false}) async {
    if (!mounted) return;
    if (!silent) setState(() => _loading = true);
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
      final items = await loader.load(branchId: branchId, tracksExpiry: tracksExpiry);
      await NotificationReadStore.instance.markSeen(items.map(notificationId));
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _items = <AppNotification>[];
          _loading = false;
        });
      }
    }
  }

  IconData _iconFor(NotificationKind kind) {
    switch (kind) {
      case NotificationKind.backupOverdue:
        return Icons.backup_outlined;
      case NotificationKind.subscriptionExpired:
      case NotificationKind.subscriptionExpiring:
        return Icons.workspace_premium_outlined;
      case NotificationKind.subscribersExpiring:
        return Icons.people_alt_outlined;
      case NotificationKind.outOfStock:
      case NotificationKind.lowStock:
        return Icons.inventory_2_outlined;
      case NotificationKind.expiringBatches:
        return Icons.event_busy_outlined;
      case NotificationKind.activeOrders:
        return Icons.soup_kitchen_outlined;
    }
  }

  Color _colorFor(NotificationSeverity severity, AppColors colors) {
    switch (severity) {
      case NotificationSeverity.danger:
        return colors.danger;
      case NotificationSeverity.warning:
        return colors.warning;
      case NotificationSeverity.info:
        return colors.info;
    }
  }

  Color _surfaceFor(NotificationSeverity severity, AppColors colors) {
    switch (severity) {
      case NotificationSeverity.danger:
        return colors.dangerSurface;
      case NotificationSeverity.warning:
        return colors.warningSurface;
      case NotificationSeverity.info:
        return colors.infoSurface;
    }
  }

  Future<void> _open(AppNotification item) async {
    Widget? target;
    switch (item.section) {
      case HomeSection.backup:
        target = const BackupCenterScreen();
        break;
      case HomeSection.subscription:
        target = const TenantSubscriptionScreen();
        break;
      case HomeSection.clients:
        target = const ClientsScreen();
        break;
      case HomeSection.inventory:
        target = const InventoryScreen();
        break;
      case HomeSection.kitchen:
        target = const KitchenDisplayScreen();
        break;
      default:
        target = null;
    }
    if (target == null) return;
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(builder: (_) => target!));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(saasText(strings, 'notifications_title'))),
      body: _loading
          ? LoadingState(message: strings.t('loading'))
          : RefreshIndicator(
              onRefresh: _load,
              child: _items.isEmpty
                  ? ListView(
                      children: <Widget>[
                        const SizedBox(height: 80),
                        EmptyState(
                          icon: Icons.notifications_none,
                          title: saasText(strings, 'notifications_empty'),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: AppSpacing.pagePadding,
                      itemCount: _items.length,
                      itemBuilder: (context, index) {
                        final item = _items[index];
                        final color = _colorFor(item.severity, colors);
                        return AppCard(
                          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                          padding: const EdgeInsets.all(AppSpacing.md),
                          onTap: () => _open(item),
                          child: Row(
                            children: <Widget>[
                              Container(
                                padding: const EdgeInsets.all(AppSpacing.sm),
                                decoration: BoxDecoration(
                                  color: _surfaceFor(item.severity, colors),
                                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                                ),
                                child: Icon(_iconFor(item.kind), color: color, size: 20),
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      saasText(strings, item.titleKey),
                                      style: const TextStyle(fontWeight: FontWeight.w700),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      saasFormat(strings, item.bodyKey, item.args),
                                      style: TextStyle(color: colors.muted, fontSize: 12.5),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.chevron_right, color: colors.muted),
                            ],
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}
