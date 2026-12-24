import '../../data/database/app_database.dart';
import '../../data/repositories/cheque_repository.dart';
import '../../data/repositories/license_repository.dart';
import '../../data/repositories/product_batch_repository.dart';
import '../../data/repositories/product_repository.dart';
import '../../data/repositories/shift_repository.dart';
import '../../data/repositories/subscriber_repository.dart';
import '../../data/repositories/tenant_subscription_repository.dart';
import '../analytics/due_subscribers.dart';
import '../analytics/stock_alerts.dart';
import '../backup/backup_service.dart';
import '../licensing/subscription_policy.dart';
import 'reminder_models.dart';
import 'reminder_planner.dart';

/// يجمع التذكيرات المحتملة من بيانات قاعدة البيانات المحلية.
class ReminderSources {
  ReminderSources(this._database);

  final AppDatabase _database;

  Future<List<ReminderSourceItem>> load({
    required DateTime now,
    required int baseMinute,
    int? branchId,
    bool tracksExpiry = false,
  }) async {
    final items = <ReminderSourceItem>[];
    final today = startOfDay(now);
    final checkToday = atMinuteOfDay(today, baseMinute);

    // 1) العملاء المدينون (تنبيه دوري ما دام فيه مديونيات)
    final subscribers = await SubscriberRepository(_database).list(branchId: branchId);
    final debtors = subscribers.where((s) => s.debts > 0).toList();
    if (debtors.isNotEmpty) {
      final total = debtors.fold<double>(0, (sum, s) => sum + s.debts);
      items.add(
        ReminderSourceItem(
          type: ReminderType.debts,
          key: 'debts',
          titleKey: 'rem_debts_title',
          bodyKey: 'rem_debts_body',
          args: <String, Object>{
            'count': debtors.length,
            'total': total.toStringAsFixed(0),
          },
          dueAt: checkToday,
          target: ReminderTarget.debts,
          useLead: false,
          recurring: true,
        ),
      );
    }

    // 2) اشتراكات العملاء/الجيم التي تنتهي خلال 14 يوماً
    for (final subscriber in subscribers) {
      if (subscriber.status != 'active' || subscriber.endDate == null) continue;
      final days = daysUntil(subscriber.endDate, now: now);
      if (days < 0 || days > 14) continue;
      items.add(
        ReminderSourceItem(
          type: ReminderType.memberships,
          key: 'member:${subscriber.id}',
          titleKey: 'rem_membership_title',
          bodyKey: 'rem_membership_body',
          args: <String, Object>{'name': subscriber.name, 'days': days},
          dueAt: atMinuteOfDay(subscriber.endDate!, baseMinute),
          target: ReminderTarget.clients,
        ),
      );
    }

    // 3) الشيكات المعلقة
    final chequeRepo = ChequeRepository(_database);
    final cheques = await chequeRepo.listCheques(status: 'pending', branchId: branchId);
    for (final cheque in cheques) {
      items.add(
        ReminderSourceItem(
          type: ReminderType.cheques,
          key: 'cheque:${cheque.id}',
          titleKey: 'rem_cheque_title',
          bodyKey: cheque.isIncoming ? 'rem_cheque_in_body' : 'rem_cheque_out_body',
          args: <String, Object>{
            'party': cheque.partyName,
            'amount': cheque.amount.toStringAsFixed(0),
          },
          dueAt: atMinuteOfDay(cheque.dueDate, baseMinute),
          target: ReminderTarget.cheques,
        ),
      );
    }

    // 4) الأقساط غير المسددة
    final installments = await chequeRepo.listInstallments(
      branchId: branchId,
      onlyUnpaid: true,
    );
    for (final installment in installments) {
      if (installment.remaining <= 0) continue;
      items.add(
        ReminderSourceItem(
          type: ReminderType.installments,
          key: 'installment:${installment.id}',
          titleKey: 'rem_installment_title',
          bodyKey: 'rem_installment_body',
          args: <String, Object>{
            'name': installment.customerName,
            'title': installment.title,
            'amount': installment.remaining.toStringAsFixed(0),
          },
          dueAt: atMinuteOfDay(installment.dueDate, baseMinute),
          target: ReminderTarget.cheques,
        ),
      );
    }

    // 5) التشغيلات قاربة الانتهاء (للأنشطة التي تتابع الصلاحية)
    if (tracksExpiry) {
      final batches = await ProductBatchRepository(_database).nearExpiry(
        withinDays: 30,
        branchId: branchId,
      );
      for (final batch in batches) {
        final expiry = batch.expiryDate;
        if (expiry == null) continue;
        items.add(
          ReminderSourceItem(
            type: ReminderType.batches,
            key: 'batch:${batch.id}',
            titleKey: 'rem_batch_title',
            bodyKey: 'rem_batch_body',
            args: <String, Object>{
              'name': batch.productName ?? '',
              'batch': batch.batchNo ?? '',
              'days': batch.daysUntilExpiry ?? 0,
            },
            dueAt: atMinuteOfDay(expiry, baseMinute),
            target: ReminderTarget.inventory,
          ),
        );
      }
    }

    // 6) نقص المخزون (تنبيه دوري)
    final products = await ProductRepository(_database).list(branchId: branchId);
    final stockAlerts = analyzeStock(products);
    final outCount = stockAlerts.where((a) => a.level == StockAlertLevel.out).length;
    final lowCount = stockAlerts.where((a) => a.level == StockAlertLevel.low).length;
    if (outCount + lowCount > 0) {
      items.add(
        ReminderSourceItem(
          type: ReminderType.stock,
          key: 'stock',
          titleKey: 'rem_stock_title',
          bodyKey: outCount > 0 ? 'rem_stock_out_body' : 'rem_stock_low_body',
          args: <String, Object>{'out': outCount, 'low': lowCount},
          dueAt: checkToday,
          target: ReminderTarget.inventory,
          useLead: false,
          recurring: true,
        ),
      );
    }

    // 7) النسخة الاحتياطية (كل 7 أيام)
    final lastBackup = await BackupService(_database).lastBackupAt();
    if (lastBackup == null) {
      items.add(
        ReminderSourceItem(
          type: ReminderType.backup,
          key: 'backup',
          titleKey: 'rem_backup_title',
          bodyKey: 'rem_backup_never',
          dueAt: checkToday,
          target: ReminderTarget.backup,
          useLead: false,
          recurring: true,
        ),
      );
    } else {
      final dueDate = lastBackup.add(const Duration(days: 7));
      items.add(
        ReminderSourceItem(
          type: ReminderType.backup,
          key: 'backup',
          titleKey: 'rem_backup_title',
          bodyKey: 'rem_backup_body',
          dueAt: atMinuteOfDay(dueDate, baseMinute),
          target: ReminderTarget.backup,
          recurring: true,
        ),
      );
    }

    // 8) اشتراك المنصة
    final subscription = await TenantSubscriptionRepository(_database).current();
    if (subscription != null && subscription.expiresAt != null && !subscription.isCancelled) {
      final status = evaluateSubscription(subscription, now);
      if (status.health == SubscriptionHealth.expired ||
          status.health == SubscriptionHealth.expiringSoon ||
          status.health == SubscriptionHealth.grace) {
        items.add(
          ReminderSourceItem(
            type: ReminderType.subscription,
            key: 'subscription',
            titleKey: 'rem_subscription_title',
            bodyKey: status.health == SubscriptionHealth.expired
                ? 'rem_subscription_expired'
                : 'rem_subscription_expiring',
            args: <String, Object>{
              'plan': subscription.planName,
              'days': (status.daysLeft ?? 0).abs(),
            },
            dueAt: atMinuteOfDay(subscription.expiresAt!, baseMinute),
            target: ReminderTarget.subscription,
            recurring: true,
          ),
        );
      }
    }

    // 9) التراخيص والعقود
    final licenses = await LicenseRepository(_database).listAlerts();
    for (final alert in licenses) {
      if (alert.status != 'active') continue;
      items.add(
        ReminderSourceItem(
          type: ReminderType.licenses,
          key: 'license:${alert.id}',
          titleKey: alert.kind == 'contract' ? 'rem_contract_title' : 'rem_license_title',
          bodyKey: 'rem_license_body',
          args: <String, Object>{'title': alert.title, 'days': alert.daysLeft},
          dueAt: atMinuteOfDay(alert.expiresAt, baseMinute),
          target: ReminderTarget.licenses,
        ),
      );
    }

    // 10) الورديات خلال الأيام السبعة القادمة (قبل 30 دقيقة من البداية)
    final shifts = await ShiftRepository(_database).list(
      branchId: branchId,
      from: today,
      to: today.add(const Duration(days: 7)),
    );
    for (final shift in shifts) {
      if (shift.status == 'cancelled') continue;
      final parts = shift.startTime.split(':');
      final hour = parts.isNotEmpty ? int.tryParse(parts[0].trim()) ?? 0 : 0;
      final minute = parts.length > 1 ? int.tryParse(parts[1].trim()) ?? 0 : 0;
      final start = DateTime(
        shift.shiftDate.year,
        shift.shiftDate.month,
        shift.shiftDate.day,
        hour,
        minute,
      );
      items.add(
        ReminderSourceItem(
          type: ReminderType.shifts,
          key: 'shift:${shift.id}',
          titleKey: 'rem_shift_title',
          bodyKey: 'rem_shift_body',
          args: <String, Object>{'name': shift.employeeName, 'time': shift.startTime},
          dueAt: start,
          target: ReminderTarget.shifts,
          leadMinutes: 30,
        ),
      );
    }

    return items;
  }
}
