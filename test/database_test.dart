import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/data_exception.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/auth_repository.dart';
import 'package:library_management/data/repositories/product_repository.dart';
import 'package:library_management/data/repositories/sales_repository.dart';
import 'package:library_management/data/repositories/settings_repository.dart';
import 'package:library_management/data/repositories/subscriber_repository.dart';
import 'package:library_management/data/repositories/subscription_plan_repository.dart';
import 'package:library_management/models/models.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase database;
  late AuthRepository authRepository;
  late SubscriberRepository subscriberRepository;
  late ProductRepository productRepository;
  late SalesRepository salesRepository;
  late SettingsRepository settingsRepository;
  late SubscriptionPlanRepository planRepository;

  setUp(() async {
    database = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    authRepository = AuthRepository(database);
    subscriberRepository = SubscriberRepository(database);
    productRepository = ProductRepository(database);
    salesRepository = SalesRepository(database);
    settingsRepository = SettingsRepository(database);
    planRepository = SubscriptionPlanRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  test('schema seeds default plans and settings', () async {
    final plans = await planRepository.list();
    expect(plans.length, 4);
    expect(await settingsRepository.getDouble('tax_rate'), 15.0);
  });

  test('creates user with hashed password and authenticates', () async {
    final user = await authRepository.createUser(
      username: 'admin',
      password: 'secret123',
      role: UserRole.admin,
    );
    expect(user.passwordHash, isNot('secret123'));
    expect(user.passwordHash, isNotEmpty);
    expect(user.passwordSalt, isNotEmpty);
    expect(await authRepository.authenticate('admin', 'secret123'), isNotNull);
    expect(await authRepository.authenticate('admin', 'wrong-pass'), isNull);
    await expectLater(
      authRepository.createUser(username: 'admin', password: 'another1'),
      throwsA(isA<DataException>()),
    );
  });

  test('creates subscriber with subscription record and payment', () async {
    final plan = (await planRepository.list()).first;
    final subscriber = await subscriberRepository.createSubscriber(
      name: 'أحمد علي',
      phone: '01000000000',
      planId: plan.id,
      subscriptionType: plan.nameAr,
      subscriptionAmount: plan.price,
      endDate: DateTime.now().add(const Duration(days: 30)),
    );
    expect(subscriber.id, isNotNull);
    final subscriptions = await subscriberRepository.subscriptionHistory(subscriber.id!);
    expect(subscriptions.length, 1);
    final payments = await subscriberRepository.paymentsForSubscriber(subscriber.id!);
    expect(payments.length, 1);
    expect(payments.first.type, 'subscription');

    await subscriberRepository.softDelete(subscriber.id!);
    final list = await subscriberRepository.list();
    expect(list.where((s) => s.id == subscriber.id), isEmpty);
  });

  test('creates sale, updates stock, and charges subscriber debt', () async {
    final product = await productRepository.create(
      name: 'دفتر',
      buyPrice: 5,
      sellPrice: 10,
      stock: 10,
      minStock: 2,
    );
    final subscriber = await subscriberRepository.createSubscriber(name: 'سارة');

    final sale = await salesRepository.createSale(
      subscriberId: subscriber.id,
      items: <SaleItemDraft>[
        SaleItemDraft(
          productId: product.id!,
          productName: product.name,
          quantity: 2,
          unitPrice: 10,
        ),
      ],
      taxRate: 10,
      includeTax: true,
      paymentMethod: 'credit',
      paidAmount: 5,
    );

    expect(sale.totalAmount, closeTo(22.0, 0.001));
    expect(sale.remainingAmount, closeTo(17.0, 0.001));

    final updatedProduct = await productRepository.getById(product.id!);
    expect(updatedProduct!.stock, 8.0);

    final updatedSubscriber = await subscriberRepository.getById(subscriber.id!);
    expect(updatedSubscriber!.debts, closeTo(17.0, 0.001));

    final items = await salesRepository.itemsForSale(sale.id!);
    expect(items.length, 1);

    final debtHistory = await subscriberRepository.debtHistory(subscriber.id!);
    expect(debtHistory.length, 1);
    expect(debtHistory.first.type, 'charge');

    // الكمية غير المتوفرة ترفض العملية وتترك المخزون كما هو
    await expectLater(
      salesRepository.createSale(
        items: <SaleItemDraft>[
          SaleItemDraft(
            productId: product.id!,
            productName: product.name,
            quantity: 50,
            unitPrice: 10,
          ),
        ],
        paidAmount: 0,
      ),
      throwsA(isA<DataException>()),
    );
    final afterFailed = await productRepository.getById(product.id!);
    expect(afterFailed!.stock, 8.0);
  });

  test('payDebt reduces debt and records ledger entries', () async {
    final subscriber = await subscriberRepository.createSubscriber(name: 'محمد');
    await subscriberRepository.addDebt(
      subscriberId: subscriber.id!,
      amount: 100,
      notes: 'دين يدوي',
    );
    var updated = await subscriberRepository.getById(subscriber.id!);
    expect(updated!.debts, 100);

    updated = await subscriberRepository.payDebt(subscriberId: subscriber.id!, amount: 40);
    expect(updated.debts, 60);

    final history = await subscriberRepository.debtHistory(subscriber.id!);
    expect(history.length, 2);

    final stats = await subscriberRepository.debtStats();
    expect(stats['totalDebts'], 60.0);
  });

  test('settings can be updated', () async {
    await settingsRepository.setValue('tax_rate', '12');
    expect(await settingsRepository.getDouble('tax_rate'), 12.0);
  });
}
