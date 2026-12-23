import '../../data/repositories/order_repository.dart';
import '../../data/repositories/product_batch_repository.dart';
import '../../data/repositories/product_repository.dart';
import '../../data/repositories/subscriber_repository.dart';
import '../../data/repositories/tenant_subscription_repository.dart';
import '../analytics/stock_alerts.dart';
import '../backup/backup_service.dart';
import 'notification_center.dart';

/// يجمع بيانات التنبيهات من المستودعات ثم يبني القائمة عبر [buildNotifications].
class NotificationLoader {
  NotificationLoader({
    required this.backupService,
    required this.tenantSubscriptionRepository,
    required this.subscriberRepository,
    required this.productRepository,
    required this.productBatchRepository,
    required this.orderRepository,
  });

  final BackupService backupService;
  final TenantSubscriptionRepository tenantSubscriptionRepository;
  final SubscriberRepository subscriberRepository;
  final ProductRepository productRepository;
  final ProductBatchRepository productBatchRepository;
  final OrderRepository orderRepository;

  Future<List<AppNotification>> load({
    int? branchId,
    bool tracksExpiry = false,
    DateTime? now,
  }) async {
    final at = now ?? DateTime.now();
    final lastBackup = await backupService.lastBackupAt();
    final subscription = await tenantSubscriptionRepository.current();
    final subscribers = await subscriberRepository.list(branchId: branchId);
    final products = await productRepository.list(branchId: branchId);
    final alerts = analyzeStock(products);
    final outOfStock = alerts.where((a) => a.level == StockAlertLevel.out).length;
    final lowStock = alerts.where((a) => a.level == StockAlertLevel.low).length;
    var expiringSubscribers = 0;
    for (final s in subscribers) {
      if (s.status != 'active' || s.endDate == null) continue;
      final days = s.endDate!.difference(at).inDays;
      if (days >= 0 && days <= 7) expiringSubscribers++;
    }
    var expiringBatches = 0;
    if (tracksExpiry) {
      expiringBatches =
          (await productBatchRepository.nearExpiry(withinDays: 30, branchId: branchId)).length;
    }
    final activeOrders =
        (await orderRepository.listOrders(branchId: branchId, activeOnly: true)).length;

    return buildNotifications(
      NotificationInputs(
        now: at,
        lastBackupAt: lastBackup,
        subscription: subscription,
        subscribersExpiring: expiringSubscribers,
        lowStock: lowStock,
        outOfStock: outOfStock,
        expiringBatches: expiringBatches,
        activeOrders: activeOrders,
      ),
    );
  }
}
