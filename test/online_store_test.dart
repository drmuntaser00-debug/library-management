import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/kpi_repository.dart';
import 'package:library_management/data/repositories/product_repository.dart';
import 'package:library_management/data/repositories/sales_repository.dart';
import 'package:library_management/data/repositories/settings_repository.dart';
import 'package:library_management/services/analytics/kpi_engine.dart';
import 'package:library_management/services/store/store_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FakeApi implements StoreApi {
  final calls = <Map<String, Object?>>[];
  Map<String, dynamic> Function(String action, Map<String, Object?> body)? reply;

  @override
  Future<StoreApiResult> call(String action, Map<String, Object?> body) async {
    calls.add(<String, Object?>{...body, 'action': action});
    return StoreApiResult(200, reply?.call(action, body) ?? <String, dynamic>{'ok': true});
  }
}

void main() {
  sqfliteFfiInit();
  late AppDatabase database;
  late _FakeApi api;
  late StoreService service;
  late SettingsRepository settings;

  setUp(() async {
    database = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
    api = _FakeApi();
    settings = SettingsRepository(database);
    service = StoreService(
      api: api,
      shop: 'team1',
      settings: settings,
      products: ProductRepository(database),
      sales: SalesRepository(database),
    );
  });

  tearDown(() async => database.close());

  Future<int> product(String name, double price, double stock, {String unit = 'قطعة'}) {
    final now = DateTime(2026, 1, 1).toIso8601String();
    return database.db.insert('products', <String, Object?>{
      'name': name,
      'buy_price': price / 2,
      'sell_price': price,
      'stock': stock,
      'unit': unit,
      'created_at': now,
      'updated_at': now,
    });
  }

  test('publishing sends priced items with stock, services without a limit', () async {
    final shirt = await product('Shirt', 300, 4);
    await product('Free gift', 0, 10);
    final service2 = await product('Gift wrap', 20, 0, unit: 'خدمة');
    expect(() => service.publish(const StoreProfile(slug: 'Bad Slug!', name: 'x')), throwsA(isA<StoreException>()));
    final n = await service.publish(const StoreProfile(slug: 'my-shop', name: 'My Shop', currency: 'EGP'));
    expect(n, 2);
    final sent = api.calls.last;
    expect(sent['action'], 'publish');
    expect(sent['shop'], 'team1');
    final products = (sent['products'] as List).cast<Map<String, Object?>>();
    expect(products.map((p) => p['key']), containsAll(<String>['$shirt', '$service2']));
    expect(products.firstWhere((p) => p['key'] == '$shirt')['qty'], 4);
    expect(products.firstWhere((p) => p['key'] == '$service2')['qty'], isNull);
    final profile = await service.loadProfile();
    expect(profile.isPublished, isTrue);
    expect(profile.slug, 'my-shop');
  });

  test('delivering an online order makes a local invoice, takes stock and closes the order', () async {
    final shirt = await product('Shirt', 300, 4);
    final order = OnlineOrder.fromJson(<String, dynamic>{
      'id': 'o1',
      'orderNo': 'W261226-AB12',
      'customer': 'Mona',
      'phone': '01000000000',
      'items': <Map<String, Object?>>[
        <String, Object?>{'key': '$shirt', 'name': 'Shirt', 'qty': 2, 'price': 300},
        <String, Object?>{'key': '999', 'name': 'Old item', 'qty': 1, 'price': 50},
      ],
      'total': 650,
      'status': 'new',
    });
    final sale = await service.deliver(order);
    expect(sale.totalAmount, 650);
    expect(sale.orderType, 'online');
    final stock = await database.db.query('products', where: 'id = ?', whereArgs: <Object?>[shirt]);
    expect((stock.first['stock'] as num).toDouble(), 2);
    expect(api.calls.map((c) => c['status']), <Object?>['accepted', 'delivered']);
    expect(api.calls.last['invoice'], sale.invoiceNumber);
    // نفس الطلب مرتين ما يعملش فاتورتين.
    final again = await service.deliver(order);
    expect(again.id, sale.id);

    api.reply = (action, body) => <String, dynamic>{
          'days': <Map<String, Object?>>[
            <String, Object?>{'day': '2026-12-01', 'views': 30},
            <String, Object?>{'day': '2026-12-02', 'views': 20},
          ],
        };
    final now = DateTime.now();
    expect(await service.refreshViews(DateTime(now.year, now.month)), 50);
    final periods = await KpiRepository(database, settings)
        .monthlyPeriods(reference: DateTime(now.year, now.month), months: 1);
    final p = periods.single;
    expect(p.onlineOrders, 1);
    expect(p.storeViews, 50);
    final health = evaluateKpis(businessType: 'online_store', periods: periods);
    double? v(String id) => health.results.firstWhere((r) => r.kpi.id == id).value;
    expect(v('online_conversion'), 2);
    expect(v('online_aov'), 650);
    expect(v('online_share'), 100);
  });
}
