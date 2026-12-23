import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../models/subscription_plan.dart';
import '../data_exception.dart';
import '../database/app_database.dart';

class SubscriptionPlanRepository {
  SubscriptionPlanRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  Future<List<SubscriptionPlan>> list({bool onlyActive = false}) async {
    final rows = await _db.query(
      'subscription_plans',
      where: onlyActive ? 'is_active = 1' : null,
      orderBy: 'duration_days ASC',
    );
    return rows.map(SubscriptionPlan.fromMap).toList();
  }

  Future<SubscriptionPlan?> getById(int id) async {
    final rows = await _db.query(
      'subscription_plans',
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return SubscriptionPlan.fromMap(rows.first);
  }

  Future<SubscriptionPlan?> getByCode(String code) async {
    final rows = await _db.query(
      'subscription_plans',
      where: 'code = ?',
      whereArgs: <Object?>[code],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return SubscriptionPlan.fromMap(rows.first);
  }

  Future<SubscriptionPlan> updatePlan(SubscriptionPlan plan) async {
    final id = plan.id;
    if (id == null) throw const DataException('معرف الخطة غير موجود');
    final updated = plan.copyWith(updatedAt: DateTime.now());
    await _db.update(
      'subscription_plans',
      updated.toMap()..remove('id'),
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    return updated;
  }

  Future<SubscriptionPlan> createPlan({
    required String code,
    required String name,
    required String nameAr,
    required double price,
    required int durationDays,
    int maxUsers = 3,
    int maxSubscribers = 100,
    int maxProducts = 500,
    List<String> features = const <String>[],
  }) async {
    final trimmedCode = code.trim();
    if (trimmedCode.isEmpty) throw const DataException('كود الخطة مطلوب');
    if (durationDays <= 0) throw const DataException('مدة الخطة يجب أن تكون أكبر من صفر');
    final existing = await getByCode(trimmedCode);
    if (existing != null) throw const DataException('كود الخطة مستخدم بالفعل');
    final nowDate = DateTime.now();
    final now = nowDate.toIso8601String();
    final id = await _db.insert('subscription_plans', <String, Object?>{
      'code': trimmedCode,
      'name': name.trim(),
      'name_ar': nameAr.trim(),
      'price': price,
      'duration_days': durationDays,
      'max_users': maxUsers,
      'max_subscribers': maxSubscribers,
      'max_products': maxProducts,
      'features': jsonEncode(features),
      'is_active': 1,
      'created_at': now,
      'updated_at': now,
    });
    return SubscriptionPlan(
      id: id,
      code: trimmedCode,
      name: name.trim(),
      nameAr: nameAr.trim(),
      price: price,
      durationDays: durationDays,
      maxUsers: maxUsers,
      maxSubscribers: maxSubscribers,
      maxProducts: maxProducts,
      features: features,
      isActive: true,
      createdAt: nowDate,
      updatedAt: nowDate,
    );
  }
}
