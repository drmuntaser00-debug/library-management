import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import '../../models/models.dart';
import '../../services/security/branch_scope.dart';
import '../../utils/type_parsers.dart';
import '../data_exception.dart';
import '../database/app_database.dart';
import '../../services/security/current_actor.dart';
import '../../l10n/ui_strings.dart';

class SubscriberRepository {
  SubscriberRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  Future<List<Subscriber>> list({
    String? search,
    String? status,
    int? branchId,
    bool includeDeleted = false,
  }) async {
    final where = <String>[];
    final args = <Object?>[];
    if (!includeDeleted) where.add('deleted_at IS NULL');
    if (search != null && search.trim().isNotEmpty) {
      where.add('(name LIKE ? OR phone LIKE ?)');
      final term = '%${search.trim()}%';
      args.addAll(<Object?>[term, term]);
    }
    if (status != null && status.isNotEmpty && status != 'all') {
      where.add('status = ?');
      args.add(status);
    }
    final effectiveBranch = BranchScope.effectiveBranchId(branchId);
    if (effectiveBranch != null) {
      where.add('(branch_id = ? OR branch_id IS NULL)');
      args.add(effectiveBranch);
    }
    final rows = await _db.query(
      'subscribers',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args,
      orderBy: 'registration_date DESC',
    );
    return rows.map(Subscriber.fromMap).toList();
  }

  Future<Subscriber?> getById(int id) async {
    final rows = await _db.query(
      'subscribers',
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Subscriber.fromMap(rows.first);
  }

  Future<int> count({String? status}) async {
    final where = <String>['deleted_at IS NULL'];
    final args = <Object?>[];
    if (status != null && status.isNotEmpty) {
      where.add('status = ?');
      args.add(status);
    }
    final rows = await _db.rawQuery(
      'SELECT COUNT(*) AS c FROM subscribers WHERE ${where.join(' AND ')}',
      args,
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  /// إنشاء مشترك جديد مع سجل اشتراك ودفعة الاشتراك في معاملة واحدة.
  Future<Subscriber> createSubscriber({
    required String name,
    String? phone,
    String? notes,
    String status = 'active',
    int? planId,
    String? subscriptionType,
    double subscriptionAmount = 0,
    DateTime? endDate,
    String paymentMethod = 'cash',
    int? branchId,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) throw const DataException('err_subscriber_name_required');
    final nowDate = DateTime.now();
    final now = nowDate.toIso8601String();
    final effectiveEnd = endDate ?? nowDate.add(const Duration(days: 30));
    final scopedBranchId = BranchScope.resolveWritableBranch(branchId);

    return _db.transaction<Subscriber>((txn) async {
      final id = await txn.insert('subscribers', <String, Object?>{
        ...CurrentActor.columns,
        'name': trimmedName,
        'phone': phone?.trim(),
        'notes': notes?.trim(),
        'status': status,
        'plan_id': planId,
        'subscription_type': subscriptionType,
        'subscription_amount': subscriptionAmount,
        'registration_date': now,
        'end_date': effectiveEnd.toIso8601String(),
        'debts': 0,
        'branch_id': scopedBranchId,
        'created_at': now,
        'updated_at': now,
      });

      await txn.insert('subscriptions', <String, Object?>{
        ...CurrentActor.columns,
        'subscriber_id': id,
        'plan_id': planId,
        'type': subscriptionType,
        'amount': subscriptionAmount,
        'start_date': now,
        'end_date': effectiveEnd.toIso8601String(),
        'is_paid': 1,
        'notes': tr('note_new_subscription'),
        'created_at': now,
        'updated_at': now,
      });

      await txn.insert('payments', <String, Object?>{
        ...CurrentActor.columns,
        'subscriber_id': id,
        'type': 'subscription',
        'amount': subscriptionAmount,
        'payment_method': paymentMethod,
        'previous_debt': 0,
        'new_debt': 0,
        'notes': subscriptionType == null ? tr('note_new_subscription') : tr('note_new_subscription_of', <String, Object>{'type': subscriptionType}),
        'paid_at': now,
        'created_at': now,
      });

      return Subscriber(
        id: id,
        name: trimmedName,
        phone: phone?.trim(),
        notes: notes?.trim(),
        status: status,
        planId: planId,
        subscriptionType: subscriptionType,
        subscriptionAmount: subscriptionAmount,
        registrationDate: nowDate,
        endDate: effectiveEnd,
        debts: 0,
        createdAt: nowDate,
        updatedAt: nowDate,
      );
    });
  }

  Future<Subscriber> update(Subscriber subscriber) async {
    final id = subscriber.id;
    if (id == null) throw const DataException('err_subscriber_id_missing');
    final updated = subscriber.copyWith(updatedAt: DateTime.now());
    final data = updated.toMap()..remove('id');
    await _db.update('subscribers', data, where: 'id = ?', whereArgs: <Object?>[id]);
    return updated;
  }

  Future<void> softDelete(int id) async {
    final now = isoNow();
    await _db.update(
      'subscribers',
      <String, Object?>{'deleted_at': now, 'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> setStatus(int id, String status) async {
    await _db.update(
      'subscribers',
      <String, Object?>{'status': status, 'updated_at': isoNow()},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  /// تجديد الاشتراك مع خيار سداد جزء من الدين في نفس المعاملة.
  Future<Subscriber> renewSubscription({
    required int subscriberId,
    required int days,
    required double amount,
    double paidDebt = 0,
    int? planId,
    String? type,
    String? notes,
    String paymentMethod = 'cash',
  }) async {
    if (days <= 0) throw const DataException('err_renew_days_positive');

    return _db.transaction<Subscriber>((txn) async {
      final rows = await txn.query(
        'subscribers',
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[subscriberId],
        limit: 1,
      );
      if (rows.isEmpty) throw const DataException('err_subscriber_not_found');
      final subscriber = Subscriber.fromMap(rows.first);

      final nowDate = DateTime.now();
      final now = nowDate.toIso8601String();
      final currentEnd = subscriber.endDate;
      final start = (currentEnd != null && currentEnd.isAfter(nowDate)) ? currentEnd : nowDate;
      final newEnd = start.add(Duration(days: days));
      final currentDebt = subscriber.debts;

      var newDebt = currentDebt;
      if (paidDebt > 0 && currentDebt > 0) {
        final applied = math.min(paidDebt, currentDebt);
        newDebt = currentDebt - applied;
        await txn.insert('payments', <String, Object?>{
          ...CurrentActor.columns,
          'subscriber_id': subscriberId,
          'type': 'debt_payment',
          'amount': applied,
          'payment_method': paymentMethod,
          'previous_debt': currentDebt,
          'new_debt': newDebt,
          'notes': tr('note_partial_debt_renew'),
          'paid_at': now,
          'created_at': now,
        });
        await txn.insert('debts', <String, Object?>{
          ...CurrentActor.columns,
          'subscriber_id': subscriberId,
          'type': 'payment',
          'amount': applied,
          'balance_after': newDebt,
          'notes': tr('note_paid_renew'),
          'created_at': now,
          'updated_at': now,
        });
      }

      await txn.update(
        'subscribers',
        <String, Object?>{
          'status': 'active',
          'end_date': newEnd.toIso8601String(),
          'subscription_type': type ?? subscriber.subscriptionType,
          'subscription_amount': amount,
          'plan_id': planId ?? subscriber.planId,
          'debts': newDebt,
          'last_payment_date': now,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: <Object?>[subscriberId],
      );

      await txn.insert('subscriptions', <String, Object?>{
        ...CurrentActor.columns,
        'subscriber_id': subscriberId,
        'plan_id': planId ?? subscriber.planId,
        'type': type ?? subscriber.subscriptionType,
        'amount': amount,
        'start_date': start.toIso8601String(),
        'end_date': newEnd.toIso8601String(),
        'is_paid': 1,
        'notes': notes ?? tr('note_renewal'),
        'created_at': now,
        'updated_at': now,
      });

      await txn.insert('payments', <String, Object?>{
        ...CurrentActor.columns,
        'subscriber_id': subscriberId,
        'type': 'subscription',
        'amount': amount,
        'payment_method': paymentMethod,
        'previous_debt': currentDebt,
        'new_debt': newDebt,
        'notes': notes ?? tr('note_renewal'),
        'paid_at': now,
        'created_at': now,
      });

      final updatedRows = await txn.query(
        'subscribers',
        where: 'id = ?',
        whereArgs: <Object?>[subscriberId],
        limit: 1,
      );
      return Subscriber.fromMap(updatedRows.first);
    });
  }

  Future<Subscriber> payDebt({
    required int subscriberId,
    required double amount,
    String paymentMethod = 'cash',
    String? notes,
  }) async {
    if (amount <= 0) throw const DataException('err_amount_positive');
    return _db.transaction<Subscriber>((txn) async {
      final rows = await txn.query(
        'subscribers',
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[subscriberId],
        limit: 1,
      );
      if (rows.isEmpty) throw const DataException('err_subscriber_not_found');
      final subscriber = Subscriber.fromMap(rows.first);
      if (subscriber.debts <= 0) {
        throw const DataException('err_no_debts');
      }
      final applied = math.min(amount, subscriber.debts);
      final newDebt = subscriber.debts - applied;
      final now = isoNow();

      await txn.update(
        'subscribers',
        <String, Object?>{'debts': newDebt, 'last_payment_date': now, 'updated_at': now},
        where: 'id = ?',
        whereArgs: <Object?>[subscriberId],
      );
      await txn.insert('payments', <String, Object?>{
        ...CurrentActor.columns,
        'subscriber_id': subscriberId,
        'type': 'debt_payment',
        'amount': applied,
        'payment_method': paymentMethod,
        'previous_debt': subscriber.debts,
        'new_debt': newDebt,
        'notes': notes,
        'paid_at': now,
        'created_at': now,
      });
      await txn.insert('debts', <String, Object?>{
        ...CurrentActor.columns,
        'subscriber_id': subscriberId,
        'type': 'payment',
        'amount': applied,
        'balance_after': newDebt,
        'notes': notes,
        'created_at': now,
        'updated_at': now,
      });

      final updatedRows = await txn.query(
        'subscribers',
        where: 'id = ?',
        whereArgs: <Object?>[subscriberId],
        limit: 1,
      );
      return Subscriber.fromMap(updatedRows.first);
    });
  }

  Future<Subscriber> addDebt({
    required int subscriberId,
    required double amount,
    String? notes,
    int? saleId,
    String type = 'charge',
  }) async {
    if (amount <= 0) throw const DataException('err_debt_amount_positive');
    return _db.transaction<Subscriber>((txn) async {
      final rows = await txn.query(
        'subscribers',
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[subscriberId],
        limit: 1,
      );
      if (rows.isEmpty) throw const DataException('err_subscriber_not_found');
      final subscriber = Subscriber.fromMap(rows.first);
      final newDebt = subscriber.debts + amount;
      final now = isoNow();
      await txn.update(
        'subscribers',
        <String, Object?>{'debts': newDebt, 'updated_at': now},
        where: 'id = ?',
        whereArgs: <Object?>[subscriberId],
      );
      await txn.insert('payments', <String, Object?>{
        ...CurrentActor.columns,
        'subscriber_id': subscriberId,
        'sale_id': saleId,
        'type': 'debt_charge',
        'amount': amount,
        'previous_debt': subscriber.debts,
        'new_debt': newDebt,
        'notes': notes,
        'paid_at': now,
        'created_at': now,
      });
      await txn.insert('debts', <String, Object?>{
        ...CurrentActor.columns,
        'subscriber_id': subscriberId,
        'sale_id': saleId,
        'type': type,
        'amount': amount,
        'balance_after': newDebt,
        'notes': notes,
        'created_at': now,
        'updated_at': now,
      });
      final updatedRows = await txn.query(
        'subscribers',
        where: 'id = ?',
        whereArgs: <Object?>[subscriberId],
        limit: 1,
      );
      return Subscriber.fromMap(updatedRows.first);
    });
  }

  Future<Subscriber> clearDebt({required int subscriberId, String? notes}) async {
    return _db.transaction<Subscriber>((txn) async {
      final rows = await txn.query(
        'subscribers',
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[subscriberId],
        limit: 1,
      );
      if (rows.isEmpty) throw const DataException('err_subscriber_not_found');
      final subscriber = Subscriber.fromMap(rows.first);
      if (subscriber.debts <= 0) return subscriber;
      final now = isoNow();
      await txn.update(
        'subscribers',
        <String, Object?>{'debts': 0.0, 'last_payment_date': now, 'updated_at': now},
        where: 'id = ?',
        whereArgs: <Object?>[subscriberId],
      );
      await txn.insert('payments', <String, Object?>{
        ...CurrentActor.columns,
        'subscriber_id': subscriberId,
        'type': 'clear',
        'amount': subscriber.debts,
        'previous_debt': subscriber.debts,
        'new_debt': 0.0,
        'notes': notes ?? tr('note_debt_cleared'),
        'paid_at': now,
        'created_at': now,
      });
      await txn.insert('debts', <String, Object?>{
        ...CurrentActor.columns,
        'subscriber_id': subscriberId,
        'type': 'clear',
        'amount': subscriber.debts,
        'balance_after': 0.0,
        'notes': notes ?? tr('note_debt_cleared'),
        'created_at': now,
        'updated_at': now,
      });
      final updatedRows = await txn.query(
        'subscribers',
        where: 'id = ?',
        whereArgs: <Object?>[subscriberId],
        limit: 1,
      );
      return Subscriber.fromMap(updatedRows.first);
    });
  }

  Future<List<DebtEntry>> debtHistory(int subscriberId) async {
    final rows = await _db.query(
      'debts',
      where: 'subscriber_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[subscriberId],
      orderBy: 'created_at DESC',
    );
    return rows.map(DebtEntry.fromMap).toList();
  }

  Future<List<SubscriptionRecord>> subscriptionHistory(int subscriberId) async {
    final rows = await _db.query(
      'subscriptions',
      where: 'subscriber_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[subscriberId],
      orderBy: 'created_at DESC',
    );
    return rows.map(SubscriptionRecord.fromMap).toList();
  }

  Future<List<Payment>> paymentsForSubscriber(int subscriberId) async {
    final rows = await _db.query(
      'payments',
      where: 'subscriber_id = ?',
      whereArgs: <Object?>[subscriberId],
      orderBy: 'paid_at DESC',
    );
    return rows.map(Payment.fromMap).toList();
  }

  /// مدفوعات سداد الديون (debt_payment) في فترة زمنية — تُستخدم في ملخص اليوم
  /// لحساب النقدية الداخلة للدرج من تحصيل الديون.
  Future<List<Payment>> debtPaymentsInRange({
    required DateTime from,
    required DateTime to,
    int? branchId,
  }) async {
    final effectiveBranch = BranchScope.effectiveBranchId(branchId);
    final where = <String>[
      "p.type = 'debt_payment'",
      'p.paid_at >= ?',
      'p.paid_at < ?',
    ];
    final args = <Object?>[from.toIso8601String(), to.toIso8601String()];
    if (effectiveBranch != null) {
      where.add('(s.branch_id = ? OR s.branch_id IS NULL)');
      args.add(effectiveBranch);
    }
    final rows = await _db.rawQuery(
      'SELECT p.* FROM payments p LEFT JOIN subscribers s ON s.id = p.subscriber_id '
      'WHERE ${where.join(' AND ')} ORDER BY p.paid_at DESC',
      args,
    );
    return rows.map(Payment.fromMap).toList();
  }

  Future<Map<String, dynamic>> debtStats() async {
    final rows = await _db.query(
      'subscribers',
      where: 'deleted_at IS NULL AND debts > 0',
      orderBy: 'debts DESC',
    );
    final subscribers = rows.map(Subscriber.fromMap).toList();
    double total = 0;
    for (final subscriber in subscribers) {
      total += subscriber.debts;
    }
    return <String, dynamic>{
      'success': true,
      'totalDebts': total,
      'debtorsCount': subscribers.length,
      'averageDebt': subscribers.isEmpty ? 0.0 : total / subscribers.length,
      'topDebtors': subscribers.take(10).toList(),
      'debtors': subscribers,
    };
  }
}
