import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/audit_log_repository.dart';
import 'package:library_management/data/repositories/auth_repository.dart';
import 'package:library_management/data/repositories/loyalty_repository.dart';
import 'package:library_management/data/repositories/product_repository.dart';
import 'package:library_management/data/repositories/purchase_repository.dart';
import 'package:library_management/data/repositories/settings_repository.dart';
import 'package:library_management/data/repositories/subscriber_repository.dart';
import 'package:library_management/data/repositories/supplier_repository.dart';
import 'package:library_management/data/repositories/tenant_subscription_repository.dart';
import 'package:library_management/models/models.dart';
import 'package:library_management/services/backup/backup_service.dart';
import 'package:library_management/services/licensing/subscription_policy.dart';
import 'package:library_management/services/security/access_guard.dart';
import 'package:library_management/services/security/permissions.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase database;
  late ProductRepository productRepository;
  late SupplierRepository supplierRepository;
  late PurchaseRepository purchaseRepository;
  late TenantSubscriptionRepository tenantRepository;
  late LoyaltyRepository loyaltyRepository;
  late SubscriberRepository subscriberRepository;
  late AuditLogRepository auditRepository;
  late SettingsRepository settingsRepository;
  late AuthRepository authRepository;
  late BackupService backupService;

  setUp(() async {
    database = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    productRepository = ProductRepository(database);
    supplierRepository = SupplierRepository(database);
    purchaseRepository = PurchaseRepository(database, productRepository);
    tenantRepository = TenantSubscriptionRepository(database);
    loyaltyRepository = LoyaltyRepository(database);
    subscriberRepository = SubscriberRepository(database);
    auditRepository = AuditLogRepository(database);
    settingsRepository = SettingsRepository(database);
    authRepository = AuthRepository(database);
    backupService = BackupService(database);
  });

  tearDown(() async {
    await database.close();
  });

  test('schema v4 tables, columns and default tenant license are ensured at open', () async {
    final tables = await database.db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    final names = tables.map((r) => r['name'] as String).toSet();
    for (final table in <String>[
      'suppliers',
      'purchase_orders',
      'purchase_items',
      'loyalty_transactions',
      'tenant_subscriptions',
      'audit_logs',
    ]) {
      expect(names.contains(table), isTrue, reason: 'missing $table');
    }
    final info = await database.db.rawQuery('PRAGMA table_info(subscribers)');
    expect(info.any((r) => r['name'] == 'loyalty_points'), isTrue);
    expect(await settingsRepository.getString('loyalty_enabled'), '1');
    final current = await tenantRepository.current();
    expect(current, isNotNull);
    expect(current!.planCode, 'local');
    expect(current.isLifetime, isTrue);
  });

  test('audit triggers record product writes', () async {
    final product = await productRepository.create(name: 'كتاب', sellPrice: 30, stock: 5);
    final entries = await auditRepository.list(entity: 'products');
    expect(entries, isNotEmpty);
    expect(entries.first.action, 'insert');
    expect(entries.first.summary, contains('كتاب'));
    expect(await auditRepository.count(), greaterThan(0));
    expect(product.id, isNotNull);
  });

  test('supplier and purchase invoice increase stock and total', () async {
    final supplier = await supplierRepository.create(name: 'شركة التوزيع', phone: '01000000000');
    final product = await productRepository.create(name: 'قلم', buyPrice: 5, sellPrice: 8, stock: 2);
    final purchase = await purchaseRepository.createPurchase(
      supplierId: supplier.id,
      items: <PurchaseItemDraft>[
        PurchaseItemDraft(
          productId: product.id!,
          productName: product.name,
          quantity: 10,
          unitCost: 4.5,
        ),
      ],
      paidAmount: 20,
    );
    expect(purchase.totalAmount, 45);
    expect(purchase.supplierName, 'شركة التوزيع');
    final updated = await productRepository.getById(product.id!);
    expect(updated!.stock, 12);
    final list = await purchaseRepository.listPurchases();
    expect(list.length, 1);
    expect(list.first.supplierName, 'شركة التوزيع');
    expect(await purchaseRepository.itemsForPurchase(purchase.id!), hasLength(1));
    expect(await purchaseRepository.totalPurchases(), 45);
    await expectLater(
      purchaseRepository.createPurchase(supplierId: supplier.id, items: <PurchaseItemDraft>[]),
      throwsA(anything),
    );
  });

  test('tenant subscription activation, expiry and cancellation', () async {
    expect(await tenantRepository.current(), isNotNull);
    final activated = await tenantRepository.activate(plan: TenantPlanOption.pro);
    expect(activated.planCode, 'pro');
    expect(activated.maxUsers, 10);
    expect(activated.expiresAt, isNotNull);
    final days = daysBetweenDates(DateTime.now(), activated.expiresAt!);
    expect(days, inInclusiveRange(363, 366));
    final latest = await tenantRepository.current();
    expect(latest!.planCode, 'pro');
    expect(latest.id, activated.id);
    expect(await tenantRepository.history(), hasLength(2));
    await tenantRepository.cancel(activated.id!);
    final cancelled = await tenantRepository.current();
    expect(cancelled!.isCancelled, isTrue);
    expect(evaluateSubscription(cancelled, DateTime.now()).isBlocked, isTrue);
  });

  test('loyalty points are earned, redeemed and tracked', () async {
    final subscriber = await subscriberRepository.createSubscriber(
      name: 'أحمد',
      phone: '01011111111',
    );
    final id = subscriber.id!;
    expect(await loyaltyRepository.pointsFor(id), 0);
    expect(await loyaltyRepository.addPoints(subscriberId: id, points: 12), 12);
    expect(await loyaltyRepository.redeemPoints(subscriberId: id, points: 5), 7);
    expect(await loyaltyRepository.addPoints(subscriberId: id, points: -100, type: 'redeem'), 0);
    await loyaltyRepository.adjustPoints(subscriberId: id, delta: 3, notes: 'هدية');
    expect(await loyaltyRepository.pointsFor(id), 3);
    final history = await loyaltyRepository.history(id);
    expect(history.length, 4);
    final top = await loyaltyRepository.topCustomers();
    expect(top.any((s) => s.id == id), isTrue);
    final reloaded = await subscriberRepository.getById(id);
    expect(reloaded!.loyaltyPoints, 3);
  });

  test('permission guard blocks employees from restricted actions', () {
    final employee = User(
      id: 1,
      username: 'emp',
      passwordHash: 'h',
      passwordSalt: 's',
      role: UserRole.employee,
      isActive: true,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    expect(
      () => requirePermission(employee, AppPermission.managePurchases),
      throwsA(anything),
    );
    expect(
      () => requirePermission(employee, AppPermission.manageSales),
      returnsNormally,
    );
  });

  test('backup export includes new tables and restore keeps tenant license', () async {
    final supplier = await supplierRepository.create(name: 'مورد');
    expect(supplier.id, isNotNull);
    await tenantRepository.activate(plan: TenantPlanOption.starter);
    final json = await backupService.exportToJson();
    final decoded = jsonDecode(json) as Map<String, dynamic>;
    final tables = decoded['tables'] as Map<String, dynamic>;
    expect(tables.containsKey('suppliers'), isTrue);
    expect(tables.containsKey('purchase_orders'), isTrue);
    expect(tables.containsKey('tenant_subscriptions'), isTrue);
    expect(tables.containsKey('loyalty_transactions'), isTrue);
    expect((tables['suppliers'] as List).length, 1);

    await supplierRepository.create(name: 'مورد إضافي');
    expect((await supplierRepository.list()).length, 2);
    await backupService.importFromJson(json);
    expect((await supplierRepository.list()).length, 1);
    final restored = await tenantRepository.current();
    expect(restored!.planCode, 'starter');
  });

  test('users and roles still work alongside audit triggers', () async {
    final user = await authRepository.createUser(
      username: 'manager',
      password: 'secret123',
      role: UserRole.admin,
    );
    expect(user.id, isNotNull);
    final entries = await auditRepository.list(entity: 'users', limit: 5);
    expect(entries, isNotEmpty);
  });
}
