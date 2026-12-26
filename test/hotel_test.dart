import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/data_exception.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/hotel_repository.dart';
import 'package:library_management/data/repositories/kpi_repository.dart';
import 'package:library_management/data/repositories/sales_repository.dart';
import 'package:library_management/data/repositories/settings_repository.dart';
import 'package:library_management/models/hotel.dart';
import 'package:library_management/services/analytics/kpi_engine.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late AppDatabase database;
  late HotelRepository repo;

  setUp(() async {
    database = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
    repo = HotelRepository(database, SalesRepository(database));
  });

  tearDown(() async => database.close());

  test('a room cannot be booked twice for overlapping nights', () async {
    final room = await repo.saveRoom(const HotelRoom(number: '101', rate: 1000));
    expect(() => repo.saveRoom(const HotelRoom(number: '101')), throwsA(isA<DataException>()));
    await repo.book(roomId: room.id!, guestName: 'A', checkIn: DateTime(2026, 12, 1), checkOut: DateTime(2026, 12, 4), rate: 1000);
    expect(
      () => repo.book(roomId: room.id!, guestName: 'B', checkIn: DateTime(2026, 12, 3), checkOut: DateTime(2026, 12, 5), rate: 1000),
      throwsA(isA<DataException>().having((e) => e.code, 'code', 'err_booking_clash')),
    );
    // المغادرة يوم 4 والوصول يوم 4 مش تعارض.
    await repo.book(roomId: room.id!, guestName: 'B', checkIn: DateTime(2026, 12, 4), checkOut: DateTime(2026, 12, 5), rate: 1000);
    expect(
      () => repo.book(roomId: room.id!, guestName: 'C', checkIn: DateTime(2026, 12, 6), checkOut: DateTime(2026, 12, 6), rate: 1),
      throwsA(isA<DataException>()),
    );
  });

  test('check-out invoices the stay, and occupancy, ADR and RevPAR add up', () async {
    final r1 = await repo.saveRoom(const HotelRoom(number: '101', rate: 1000));
    await repo.saveRoom(const HotelRoom(number: '102', rate: 1500));
    // 5 ليالي في نوفمبر (28 → 3 ديسمبر: 3 منهم في نوفمبر).
    final a = await repo.book(roomId: r1.id!, guestName: 'A', checkIn: DateTime(2026, 11, 28), checkOut: DateTime(2026, 12, 3), rate: 1000);
    await repo.setStatus(a.id!, BookingStatus.checkedIn);
    final out = await repo.checkOut(a.id!, at: DateTime(2026, 12, 3, 12));
    expect(out.status, BookingStatus.checkedOut);
    final sale = await database.db.query('sales', where: 'id = ?', whereArgs: <Object?>[out.saleId]);
    expect((sale.first['total_amount'] as num).toDouble(), 5000);
    // حجز ملغي ما بيتحسبش.
    final c = await repo.book(roomId: r1.id!, guestName: 'C', checkIn: DateTime(2026, 11, 10), checkOut: DateTime(2026, 11, 12), rate: 1000);
    await repo.setStatus(c.id!, BookingStatus.cancelled);

    final periods = await KpiRepository(database, SettingsRepository(database))
        .monthlyPeriods(reference: DateTime(2026, 11, 1), months: 1, now: DateTime(2026, 12, 20));
    final h = periods.single.hotel!;
    expect(h.availableNights, 60); // غرفتين × 30 يوم
    expect(h.soldNights, 3);
    expect(h.roomRevenue, 3000);
    final health = evaluateKpis(businessType: 'hotel', periods: periods);
    double? v(String id) => health.results.firstWhere((r) => r.kpi.id == id).value;
    expect(v('hotel_occupancy'), closeTo(5, 0.001));
    expect(v('hotel_adr'), 1000);
    expect(v('hotel_revpar'), 50);
  });
}
