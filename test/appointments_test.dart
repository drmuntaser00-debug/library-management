import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/data_exception.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/appointment_repository.dart';
import 'package:library_management/data/repositories/kpi_repository.dart';
import 'package:library_management/data/repositories/sales_repository.dart';
import 'package:library_management/data/repositories/settings_repository.dart';
import 'package:library_management/models/appointment.dart';
import 'package:library_management/models/sale.dart';
import 'package:library_management/services/analytics/kpi_engine.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late AppDatabase database;
  late SalesRepository sales;
  late AppointmentRepository repo;

  setUp(() async {
    database = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
    sales = SalesRepository(database);
    repo = AppointmentRepository(database, sales);
  });

  tearDown(() async => database.close());

  test('the same staff member cannot be booked twice at the same time', () async {
    final start = DateTime(2026, 12, 20, 10);
    await repo.create(
      customerName: 'Mona',
      employeeId: 1,
      employeeName: 'Sara',
      serviceName: 'Haircut',
      price: 200,
      start: start,
      end: start.add(const Duration(minutes: 45)),
    );
    expect(
      () => repo.create(
        customerName: 'Hala',
        employeeId: 1,
        serviceName: 'Color',
        start: start.add(const Duration(minutes: 30)),
        end: start.add(const Duration(minutes: 90)),
      ),
      throwsA(isA<DataException>().having((e) => e.code, 'code', 'err_appt_conflict')),
    );
    // موظف تاني أو وقت بعد انتهاء الموعد مسموح.
    await repo.create(customerName: 'Hala', employeeId: 2, serviceName: 'Color', start: start, end: start.add(const Duration(hours: 1)));
    await repo.create(
      customerName: 'Nour',
      employeeId: 1,
      serviceName: 'Nails',
      start: start.add(const Duration(minutes: 45)),
      end: start.add(const Duration(minutes: 75)),
    );
    final day = await repo.list(from: DateTime(2026, 12, 20), to: DateTime(2026, 12, 21));
    expect(day.length, 3);
  });

  test('finishing an appointment issues a service invoice without touching stock', () async {
    final start = DateTime(2026, 12, 20, 12);
    final a = await repo.create(customerName: 'Mona', serviceName: 'Facial', price: 350, start: start, end: start.add(const Duration(hours: 1)));
    final done = await repo.complete(a.id!);
    expect(done.status, AppointmentStatus.completed);
    expect(done.saleId, isNotNull);
    final sale = await database.db.query('sales', where: 'id = ?', whereArgs: <Object?>[done.saleId]);
    expect((sale.first['total_amount'] as num).toDouble(), 350);
    final items = await database.db.query('sale_items', where: 'sale_id = ?', whereArgs: <Object?>[done.saleId]);
    expect(items.single['product_id'], isNull);
    expect(items.single['product_name'], 'Facial');
    // ما ينفعش يتقفل مرتين.
    expect(() => repo.complete(a.id!), throwsA(isA<DataException>()));
  });

  test('products with a service unit sell with no stock', () async {
    final now = DateTime(2026, 1, 1).toIso8601String();
    final id = await database.db.insert('products', <String, Object?>{
      'name': 'Massage',
      'sell_price': 300,
      'stock': 0,
      'unit': 'خدمة',
      'created_at': now,
      'updated_at': now,
    });
    final sale = await sales.createSale(
      items: <SaleItemDraft>[const SaleItemDraft(productId: 0, productName: 'x', quantity: 1, unitPrice: 1).copyFor(id)],
      paidAmount: 300,
    );
    expect(sale.totalAmount, 300);
    final stock = await database.db.query('products', where: 'id = ?', whereArgs: <Object?>[id]);
    expect((stock.first['stock'] as num).toDouble(), 0);
  });

  test('appointment indicators: no-show, cancellations, rebooking and utilization', () async {
    final day = DateTime(2026, 11, 10, 9);
    Future<Appointment> book(int h, String who, {String source = AppointmentSource.phone, String? phone}) => repo.create(
          customerName: who,
          customerPhone: phone,
          employeeId: 7,
          serviceName: 'Cut',
          start: day.add(Duration(hours: h)),
          end: day.add(Duration(hours: h, minutes: 60)),
          source: source,
        );
    final a = await book(0, 'A', phone: '0100');
    final b = await book(1, 'B', source: AppointmentSource.online);
    final c = await book(2, 'C');
    final d = await book(3, 'D');
    await repo.complete(a.id!);
    await repo.complete(b.id!);
    await repo.setStatus(c.id!, AppointmentStatus.noShow);
    await repo.setStatus(d.id!, AppointmentStatus.cancelled);
    // A حجز الزيارة الجاية (اتسجلت دلوقتي، يعني بعد الموعد بكتير): مش محسوبة كإعادة حجز خلال 24 ساعة.
    final settings = SettingsRepository(database);
    await settings.setValue('appt_staff_hours', '8');
    final kpis = KpiRepository(database, settings);
    final periods = await kpis.monthlyPeriods(reference: DateTime(2026, 11, 1), months: 1, now: DateTime(2026, 11, 30));
    final counts = periods.single.appointments!;
    expect(counts.total, 4);
    expect(counts.noShow, 1);
    expect(counts.cancelled, 1);
    expect(counts.completed, 2);
    expect(counts.online, 1);
    expect(counts.servedMinutes, closeTo(120, 0.5));
    expect(counts.availableMinutes, 480);
    final health = evaluateKpis(businessType: 'salon', periods: periods);
    double? v(String id) => health.results.firstWhere((r) => r.kpi.id == id).value;
    expect(v('appt_no_show'), 25);
    expect(v('appt_cancel'), 25);
    expect(v('staff_utilization'), closeTo(25, 0.2));
    expect(v('online_booking'), 25);
    expect(v('rebook_rate'), 0);
  });
}

extension on SaleItemDraft {
  SaleItemDraft copyFor(int id) => SaleItemDraft(productId: id, productName: 'Massage', quantity: 1, unitPrice: 300);
}
