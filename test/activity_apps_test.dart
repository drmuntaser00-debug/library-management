import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/data_exception.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/clinic_repository.dart';
import 'package:library_management/data/repositories/order_repository.dart';
import 'package:library_management/data/repositories/product_repository.dart';
import 'package:library_management/data/repositories/recipe_stock.dart';
import 'package:library_management/data/repositories/sales_repository.dart';
import 'package:library_management/data/repositories/settings_repository.dart';
import 'package:library_management/data/repositories/study_cafe_repository.dart';
import 'package:library_management/domain/verticals/activity_layout.dart';
import 'package:library_management/domain/verticals/business_template.dart';
import 'package:library_management/models/clinic.dart';
import 'package:library_management/models/product.dart';
import 'package:library_management/models/sale.dart';
import 'package:library_management/models/user.dart';
import 'package:library_management/navigation/app_nav.dart';
import 'package:library_management/navigation/home_section.dart';
import 'package:library_management/services/analytics/stock_alerts.dart';
import 'package:library_management/services/security/permissions.dart';
import 'package:library_management/services/store/store_service.dart';
import 'package:library_management/services/sync/hub_discovery.dart';
import 'package:library_management/services/sync/hub_login_flow.dart';
import 'package:library_management/services/sync/lan_sync_hub.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FakeStoreApi implements StoreApi {
  final calls = <Map<String, Object?>>[];

  @override
  Future<StoreApiResult> call(String action, Map<String, Object?> body) async {
    calls.add(<String, Object?>{...body, 'action': action});
    return StoreApiResult(200, <String, dynamic>{'ok': true});
  }
}

User _admin() => User(
      id: 1,
      username: 'admin',
      passwordHash: 'h',
      passwordSalt: 's',
      role: UserRole.admin,
      isActive: true,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

void main() {
  sqfliteFfiInit();

  group('each activity opens as its own app', () {
    test('every screen in the three layouts exists in the app', () {
      for (final entry in kActivityLayouts.entries) {
        for (final id in entry.value.itemIds) {
          expect(kAppNavEntriesById.containsKey(id), isTrue, reason: '${entry.key}: $id');
        }
      }
    });

    test('a clinic never shows the kitchen, a restaurant never shows the clinic', () {
      final clinic = BusinessTemplate.byId('clinic');
      final restaurant = BusinessTemplate.byId('restaurant');
      expect(canAccessSection(_admin(), HomeSection.kitchen, clinic), isFalse);
      expect(canAccessSection(_admin(), HomeSection.clinic, restaurant), isFalse);
      expect(sendsToKitchen(clinic), isFalse);
      expect(sendsToKitchen(restaurant), isTrue);
      expect(activityAppTitleKey('clinic'), 'act_clinic_app');
      expect(activityAppTitleKey('retail'), 'app_name');
    });
  });

  group('clinic cycle', () {
    late AppDatabase database;
    late ClinicRepository repo;

    setUp(() async {
      database = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
      repo = ClinicRepository(database, SalesRepository(database));
    });

    tearDown(() async => database.close());

    Future<int> doctor(String name) {
      final now = DateTime(2026).toIso8601String();
      return database.db.insert('users', <String, Object?>{
        'username': name.toLowerCase().replaceAll(' ', ''),
        'full_name': name,
        'password_hash': 'h',
        'password_salt': 's',
        'role': 'doctor',
        'is_active': 1,
        'created_at': now,
        'updated_at': now,
      });
    }

    test('a patient registered twice by phone keeps one file number', () async {
      final a = await repo.registerPatient(name: 'Sara', phone: '0100', source: PatientSource.phone);
      final b = await repo.registerPatient(name: 'Sara A.', phone: '0100');
      final c = await repo.registerPatient(name: 'Omar', phone: '0111');
      expect(a.fileNo, '00001');
      expect(b.subscriberId, a.subscriberId);
      expect(c.fileNo, '00002');
      expect((await repo.patients(search: '0002')).single.name, 'Omar');
      // المريض بيتسجل من غير اشتراك ولا دفع.
      final subs = await database.db.query('subscriptions');
      expect(subs, isEmpty);
    });

    test('doctor specialty, shift fee and check-in', () async {
      final id = await doctor('Dr Mona');
      final empty = await repo.doctorProfile(id);
      expect(empty!.id, isNull);
      await repo.saveDoctorProfile(DoctorProfile(
        userId: id,
        name: 'Dr Mona',
        specialty: 'Pediatrics',
        shiftStart: '09:00',
        shiftEnd: '15:00',
        workDays: const <int>{6, 7, 1},
        consultFee: 300,
        followupFee: 100,
      ));
      expect(await repo.feeFor(id, ClinicVisitType.followup), 100);
      expect(await repo.feeFor(id, ClinicVisitType.consult), 300);
      await repo.doctorCheck(id, checkIn: true);
      final p = (await repo.doctorProfiles()).single;
      expect(p.specialty, 'Pediatrics');
      expect(p.presentOn(DateTime.now()), isTrue);
      await repo.doctorCheck(id, checkIn: false, at: DateTime.now().add(const Duration(minutes: 1)));
      expect((await repo.doctorProfile(id))!.presentOn(DateTime.now()), isFalse);
    });

    test('the doctor call shows at reception with who called', () async {
      final v = await repo.checkIn(patientName: 'Sara', doctorId: 3, doctorName: 'Dr A');
      await repo.callNext(ClinicStation.doctor, doctorId: 3, calledBy: 'Dr A');
      final calls = await repo.recentCalls();
      expect(calls.single.id, v.id);
      expect(calls.single.calledBy, 'Dr A');
    });

    test('outside lab: request printed, results entered at reception, back to the doctor', () async {
      final v = await repo.checkIn(patientName: 'Sara', doctorId: 3);
      await repo.finishConsult(
        v.id!,
        newTests: const <LabOrder>[LabOrder(testName: 'CBC', price: 150)],
        disposition: ClinicDisposition.externalLab,
        externalLab: 'Alpha lab',
        callNextPatient: false,
      );
      var visit = (await repo.getVisit(v.id!))!;
      expect(visit.station, ClinicStation.external);
      expect(visit.externalLab, 'Alpha lab');
      final test = (await repo.labOrders(v.id!)).single;
      expect(test.price, 0, reason: 'the outside lab bills the patient itself');
      await repo.externalResultsBack(v.id!, results: <int, String>{test.id!: 'Hb 12'});
      visit = (await repo.getVisit(v.id!))!;
      expect(visit.station, ClinicStation.doctor);
      expect(visit.returning, isTrue);
      expect((await repo.labOrders(v.id!)).single.result, 'Hb 12');
    });

    test('clinic lab results come back to the doctor by default', () async {
      final v = await repo.checkIn(patientName: 'Sara', doctorId: 3);
      await repo.finishConsult(v.id!, newTests: const <LabOrder>[LabOrder(testName: 'CBC')], callNextPatient: false);
      final test = (await repo.labOrders(v.id!)).single;
      await repo.saveResult(test.id!, result: 'ok');
      await repo.completeLab(v.id!, callNextPatient: false);
      expect((await repo.getVisit(v.id!))!.station, ClinicStation.doctor);
    });

    test('referral needs a destination and goes to billing', () async {
      final v = await repo.checkIn(patientName: 'Sara', doctorId: 3);
      expect(
        () => repo.finishConsult(v.id!, disposition: ClinicDisposition.referral, callNextPatient: false),
        throwsA(isA<DataException>()),
      );
      await repo.finishConsult(v.id!, disposition: ClinicDisposition.referral, referralTo: 'Cardio clinic', callNextPatient: false);
      final visit = (await repo.getVisit(v.id!))!;
      expect(visit.station, ClinicStation.pharmacy);
      expect(visit.referralTo, 'Cardio clinic');
    });

    test('admission bills the nights at discharge', () async {
      final v = await repo.checkIn(patientName: 'Sara', doctorId: 3, consultFee: 200);
      await repo.finishConsult(v.id!, disposition: ClinicDisposition.admission, bedLabel: 'B2', bedRate: 500, callNextPatient: false);
      expect((await repo.atStation(ClinicStation.admitted)).single.bedLabel, 'B2');
      final admitted = DateTime.now().subtract(const Duration(days: 2));
      await database.db.update('clinic_visits', <String, Object?>{'admitted_at': admitted.toIso8601String()}, where: 'id = ?', whereArgs: <Object?>[v.id]);
      await repo.discharge(v.id!);
      final bill = await repo.billPreview(v.id!);
      final bed = bill.firstWhere((l) => l.kind == 'bed');
      expect(bed.quantity, 2);
      expect(bed.total, 1000);
      final done = await repo.checkout(v.id!, consultLabel: 'Consult', bedLabel: 'Stay');
      expect(done.station, ClinicStation.done);
      final sale = (await database.db.query('sales', where: 'id = ?', whereArgs: <Object?>[done.saleId])).single;
      expect(sale['total_amount'], 1200);
    });
  });

  group('restaurant and study hall', () {
    late AppDatabase database;
    late SalesRepository sales;
    late OrderRepository orders;

    setUp(() async {
      database = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
      sales = SalesRepository(database);
      orders = OrderRepository(database);
    });

    tearDown(() async => database.close());

    Future<int> product(String name, {double price = 0, double stock = 0, String unit = 'قطعة', String? station, String? kind}) async {
      final p = await ProductRepository(database).create(
        name: name,
        sellPrice: price,
        stock: stock,
        unit: unit,
        kitchenStation: station,
        serviceKind: kind,
      );
      return p.id!;
    }

    test('dishes with a recipe, services and study extras are not out of stock', () async {
      final bread = await product('Bread', stock: 10);
      final burger = await product('Burger', price: 80, station: 'Grill');
      await product('Tea', price: 10, unit: SaleItemDraft.serviceUnit);
      await product('Wi-Fi', price: 5, kind: 'wifi');
      await RecipeStock.save(database.db, burger, <RecipeLine>[RecipeLine(ingredientId: bread, quantity: 1)]);
      await product('Cola', price: 20);
      final all = await ProductRepository(database).list();
      expect(all.firstWhere((p) => p.name == 'Burger').hasRecipe, isTrue);
      final out = analyzeStock(all).where((a) => a.level == StockAlertLevel.out).map((a) => a.product.name);
      expect(out, <String>['Cola']);
    });

    test('a made-to-order dish sells with no stock and reaches its station', () async {
      final shawarma = await product('Shawarma', price: 60, station: 'Grill', kind: kMadeToOrder);
      final tea = await product('Tea', price: 10, unit: SaleItemDraft.serviceUnit, station: 'Drinks');
      final all = await ProductRepository(database).list();
      expect(all.firstWhere((p) => p.id == shawarma).tracksStock, isFalse);
      final sale = await sales.createSale(
        items: <SaleItemDraft>[
          SaleItemDraft(productId: shawarma, productName: 'Shawarma', quantity: 3, unitPrice: 60),
          SaleItemDraft(productId: tea, productName: 'Tea', quantity: 1, unitPrice: 10),
        ],
        paidAmount: 190,
        sendToKitchen: true,
      );
      final items = await orders.itemsForOrder(sale.id!);
      expect(items.map((i) => i.kitchenStation), <String?>['Grill', 'Drinks']);
      expect(items.every((i) => i.kitchenStatus == 'new'), isTrue);
    });

    test('a paid cashier order goes to the kitchen and stays paid', () async {
      final burger = await product('Burger', price: 80, stock: 10, station: 'Grill');
      final cola = await product('Cola', price: 20, stock: 10, station: 'Drinks');
      final sale = await sales.createSale(
        items: <SaleItemDraft>[
          SaleItemDraft(productId: burger, productName: 'Burger', quantity: 1, unitPrice: 80, note: 'no onions'),
          SaleItemDraft(productId: cola, productName: 'Cola', quantity: 1, unitPrice: 20),
        ],
        paidAmount: 100,
        orderType: 'delivery',
        sendToKitchen: true,
        deliveryAddress: 'Street 1',
        deliveryPhone: '0100',
      );
      expect(sale.orderStatus, 'new');
      expect(sale.status, 'completed');
      expect(sale.deliveryAddress, 'Street 1');
      final items = await orders.itemsForOrder(sale.id!);
      expect(items.map((i) => i.kitchenStation), <String?>['Grill', 'Drinks']);
      expect(items.first.note, 'no onions');
      expect(items.every((i) => i.kitchenStatus == 'new'), isTrue);

      await orders.updateOrderStatus(sale.id!, 'preparing');
      expect((await orders.getOrder(sale.id!))!.status, 'completed');

      await orders.setItemKitchenStatus(items.first.id!, 'ready');
      expect((await orders.getOrder(sale.id!))!.orderStatus, 'preparing');
      await orders.setItemKitchenStatus(items.last.id!, 'ready');
      expect((await orders.getOrder(sale.id!))!.orderStatus, 'ready');

      expect((await orders.deliveryOrders()).single.id, sale.id);
      await orders.setDelivery(sale.id!, driver: 'Ali', outForDelivery: true);
      expect((await orders.getOrder(sale.id!))!.orderStatus, 'out');
      await orders.updateOrderStatus(sale.id!, 'served');
      final done = (await orders.getOrder(sale.id!))!;
      expect(done.status, 'completed');
      // المخزون اتخصم مرة واحدة بس (من الكاشير).
      final stock = (await database.db.query('products', where: 'id = ?', whereArgs: <Object?>[burger])).single['stock'];
      expect(stock, 9);
    });

    test('a dish with a recipe takes its ingredients from stock, not itself', () async {
      final chicken = await product('Chicken kg', stock: 10);
      final bread = await product('Bread', stock: 50);
      final shawarma = await product('Shawarma', price: 60);
      await RecipeStock.save(database.db, shawarma, <RecipeLine>[
        RecipeLine(ingredientId: chicken, quantity: 0.2),
        RecipeLine(ingredientId: bread, quantity: 1),
      ]);
      await sales.createSale(
        items: <SaleItemDraft>[SaleItemDraft(productId: shawarma, productName: 'Shawarma', quantity: 3, unitPrice: 60)],
        paidAmount: 180,
      );
      Future<double> stockOf(int id) async =>
          ((await database.db.query('products', where: 'id = ?', whereArgs: <Object?>[id])).single['stock'] as num).toDouble();
      expect(await stockOf(chicken), closeTo(9.4, 0.0001));
      expect(await stockOf(bread), 47);
    });

    test('tea on a student tab becomes a kitchen ticket that is not a sale', () async {
      final tea = await product('Tea', price: 10, stock: 100, kind: 'drinks');
      final wifi = await product('Wi-Fi day', price: 15, unit: 'خدمة', kind: 'wifi');
      final now = DateTime(2026).toIso8601String();
      final student = await database.db.insert('subscribers', <String, Object?>{
        'name': 'Hana',
        'status': 'active',
        'subscription_amount': 0,
        'registration_date': now,
        'debts': 0,
        'created_at': now,
        'updated_at': now,
      });
      final study = StudyCafeRepository(database);
      await study.addTabItem(memberId: student, productId: tea, productName: 'Tea', unitPrice: 10);
      await study.addTabItem(memberId: student, productId: wifi, productName: 'Wi-Fi day', unitPrice: 15);
      final tickets = await database.db.query('sales', where: "order_type = 'study'");
      expect(tickets.length, 1);
      expect(tickets.single['status'], 'kitchen_ticket');
      expect(tickets.single['total_amount'], 0);
      expect(tickets.single['customer_name'], contains('Hana'));
      final tab = (await study.getOpenTab(student))!;
      expect(tab.total, 25);
    });
  });

  group('online store', () {
    late AppDatabase database;
    late _FakeStoreApi api;
    late StoreService service;

    setUp(() async {
      database = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
      api = _FakeStoreApi();
      service = StoreService(
        api: api,
        shop: 'team1',
        settings: SettingsRepository(database),
        products: ProductRepository(database),
        sales: SalesRepository(database),
      );
    });

    tearDown(() async => database.close());

    test('medicines stay off the page unless picked, prescription medicines never', () async {
      final repo = ProductRepository(database);
      await repo.create(name: 'Notebook', sellPrice: 20, stock: 5);
      final panadol = await repo.create(name: 'Panadol', sellPrice: 30, stock: 5, genericName: 'Paracetamol', dosageForm: 'tablet');
      final augmentin = await repo.create(name: 'Augmentin', sellPrice: 90, stock: 5, genericName: 'Amoxicillin', dosageForm: 'tablet');
      await repo.setRequiresPrescription(augmentin.id!, true);

      Future<List<String>> published() async {
        await service.publish(const StoreProfile(slug: 'my-shop', name: 'My shop'));
        final products = api.calls.last['products'] as List;
        return <String>[for (final p in products) (p as Map)['name'] as String];
      }

      expect(await published(), <String>['Notebook']);
      await repo.setOnlineVisible(panadol.id!, true);
      await repo.setOnlineVisible(augmentin.id!, true);
      expect(await published(), unorderedEquals(<String>['Notebook', 'Panadol']));
    });
  });

  group('iPhone connection', () {
    test('a typed IP with no port goes to the server port', () {
      expect(normalizeHubUrl('192.168.1.20'), 'http://192.168.1.20:8090');
      expect(normalizeHubUrl('192.168.1.20:9000'), 'http://192.168.1.20:9000');
      expect(normalizeHubUrl('http://192.168.1.20'), 'http://192.168.1.20');
    });

    test('the unicast probe finds a running shop server', () async {
      final db = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
      final hub = LanSyncHub(appDatabase: db, settingsRepository: SettingsRepository(db));
      final free = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
      final port = free.port;
      await free.close();
      expect(await hub.start(port: port, token: 'pin123456'), isTrue);
      try {
        final found = await HubDiscovery.probe('127.0.0.1', port, const Duration(milliseconds: 800));
        expect(found.url, 'http://127.0.0.1:$port');
        final nobody = await HubDiscovery.probe('127.0.0.1', port + 1 > 65535 ? port - 1 : port + 1, const Duration(milliseconds: 300));
        expect(nobody.url, isNull);
      } finally {
        await hub.dispose();
        await db.close();
      }
    });
  });
}
