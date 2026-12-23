import 'package:sqflite/sqflite.dart';

import '../../models/tenant_subscription.dart';
import '../data_exception.dart';
import '../database/app_database.dart';

/// إدارة اشتراك النشاط في المنصة (الباقة الحالية وتفعيل باقة جديدة).
class TenantSubscriptionRepository {
  TenantSubscriptionRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  Future<TenantSubscription?> current() async {
    final rows = await _db.query(
      'tenant_subscriptions',
      orderBy: 'id DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return TenantSubscription.fromMap(rows.first);
  }

  /// تفعيل باقة: ينشئ سجلاً جديداً بتاريخ بداية اليوم وتاريخ انتهاء حسب الباقة.
  Future<TenantSubscription> activate({
    required TenantPlanOption plan,
    int? durationDays,
    DateTime? now,
  }) async {
    final at = now ?? DateTime.now();
    final iso = at.toIso8601String();
    DateTime? expiresAt;
    if (!plan.isLifetime) {
      final days = durationDays ?? plan.durationDays;
      if (days <= 0) throw const DataException('مدة الاشتراك يجب أن تكون أكبر من صفر');
      expiresAt = at.add(Duration(days: days));
    }
    final id = await _db.insert('tenant_subscriptions', <String, Object?>{
      'plan_code': plan.code,
      'plan_name': plan.nameEn,
      'price': plan.monthlyPrice > 0 ? plan.monthlyPrice : 0.0,
      'starts_at': iso,
      'expires_at': expiresAt?.toIso8601String(),
      'max_users': plan.maxUsers,
      'max_branches': plan.maxBranches,
      'max_products': plan.maxProducts,
      'max_subscribers': plan.maxSubscribers,
      'status': 'active',
      'notes': null,
      'created_at': iso,
      'updated_at': iso,
    });
    return TenantSubscription(
      id: id,
      planCode: plan.code,
      planName: plan.nameEn,
      price: plan.monthlyPrice,
      startsAt: at,
      expiresAt: expiresAt,
      maxUsers: plan.maxUsers,
      maxBranches: plan.maxBranches,
      maxProducts: plan.maxProducts,
      maxSubscribers: plan.maxSubscribers,
      status: 'active',
      createdAt: at,
      updatedAt: at,
    );
  }

  Future<void> cancel(int id) async {
    await _db.update(
      'tenant_subscriptions',
      <String, Object?>{
        'status': 'cancelled',
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<List<TenantSubscription>> history({int limit = 20}) async {
    final rows = await _db.query('tenant_subscriptions', orderBy: 'id DESC', limit: limit);
    return rows.map(TenantSubscription.fromMap).toList();
  }
}
