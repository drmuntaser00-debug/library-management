import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/data_exception.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/kpi_repository.dart';
import 'package:library_management/data/repositories/sales_repository.dart';
import 'package:library_management/data/repositories/settings_repository.dart';
import 'package:library_management/data/repositories/work_order_repository.dart';
import 'package:library_management/models/work_order.dart';
import 'package:library_management/services/analytics/kpi_engine.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late AppDatabase database;
  late WorkOrderRepository repo;

  setUp(() async {
    database = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
    repo = WorkOrderRepository(database, SalesRepository(database));
  });

  tearDown(() async => database.close());

  Future<int> part(String name, double stock) {
    final now = DateTime(2026, 1, 1).toIso8601String();
    return database.db.insert('products', <String, Object?>{
      'name': name,
      'buy_price': 100,
      'sell_price': 150,
      'stock': stock,
      'created_at': now,
      'updated_at': now,
    });
  }

  test('delivering an order invoices labor and parts and takes parts from stock', () async {
    final filter = await part('Oil filter', 5);
    final order = await repo.create(customerName: 'Ali', vehiclePlate: 'abc 123', laborRate: 200);
    expect(order.orderNo, startsWith('WO-'));
    expect(order.vehiclePlate, 'ABC123');
    await repo.addLabor(order.id!, description: 'Oil change', hours: 1.5, rate: 200);
    await repo.addPart(order.id!, productId: filter, description: 'Oil filter', quantity: 2, price: 150);
    await repo.addPart(order.id!, description: 'Wiper from outside', quantity: 1, price: 80, cost: 50);
    final done = await repo.deliver(order.id!);
    expect(done.status, WorkOrderStatus.delivered);
    final sale = await database.db.query('sales', where: 'id = ?', whereArgs: <Object?>[done.saleId]);
    expect((sale.first['total_amount'] as num).toDouble(), 300 + 300 + 80);
    final stock = await database.db.query('products', where: 'id = ?', whereArgs: <Object?>[filter]);
    expect((stock.first['stock'] as num).toDouble(), 3);
    expect(() => repo.addLabor(order.id!, description: 'x', hours: 1, rate: 1), throwsA(isA<DataException>()));
  });

  test('a vehicle back within 30 days is marked as a comeback, and indicators add up', () async {
    final first = await repo.create(customerName: 'Ali', vehiclePlate: 'XYZ1', laborRate: 200, technicianId: 3, openedAt: DateTime(2026, 11, 2));
    await repo.addLabor(first.id!, description: 'Brakes', hours: 2, rate: 180);
    await repo.deliver(first.id!, at: DateTime(2026, 11, 3, 12));
    final back = await repo.create(customerName: 'Ali', vehiclePlate: 'xyz 1', laborRate: 200, technicianId: 3, openedAt: DateTime(2026, 11, 20));
    expect(back.comebackOf, first.id);
    await repo.addLabor(back.id!, description: 'Brakes again', hours: 1, rate: 200);
    await repo.deliver(back.id!, at: DateTime(2026, 11, 20, 15));

    final settings = SettingsRepository(database);
    await settings.setValue('ws_tech_hours', '8');
    final periods = await KpiRepository(database, settings)
        .monthlyPeriods(reference: DateTime(2026, 11, 1), months: 1, now: DateTime(2026, 11, 30));
    final w = periods.single.workshop!;
    expect(w.delivered, 2);
    expect(w.billedHours, 3);
    expect(w.laborRevenue, 560);
    expect(w.comebacks, 1);
    expect(w.availableHours, 16); // فني واحد × يومين × 8 ساعات
    final health = evaluateKpis(businessType: 'auto_workshop', periods: periods);
    double? v(String id) => health.results.firstWhere((r) => r.kpi.id == id).value;
    expect(v('ws_comeback'), 50);
    expect(v('ws_hours_per_ro'), 1.5);
    expect(v('ws_elr'), closeTo(560 / 3 / 200 * 100, 0.01));
    expect(v('ws_tech_utilization'), closeTo(3 / 16 * 100, 0.01));
    expect(v('ws_aro'), 280);
  });
}
