import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/accounting_repository.dart';
import 'package:library_management/data/repositories/kpi_repository.dart';
import 'package:library_management/data/repositories/settings_repository.dart';
import 'package:library_management/domain/kpi/kpi_catalog.dart';
import 'package:library_management/services/accounting/ledger.dart';
import 'package:library_management/services/analytics/kpi_engine.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late AppDatabase database;

  setUp(() async {
    database = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
  });

  tearDown(() async => database.close());

  String iso(DateTime d) => d.toIso8601String();

  Future<int> product(String name, double buy, double stock) => database.db.insert('products', <String, Object?>{
        'name': name,
        'buy_price': buy,
        'sell_price': buy * 2,
        'stock': stock,
        'created_at': iso(DateTime(2026, 1, 1)),
        'updated_at': iso(DateTime(2026, 1, 1)),
      });

  Future<void> sale(int n, DateTime at, int productId, double qty, double total, {int? subscriber}) async {
    final id = await database.db.insert('sales', <String, Object?>{
      'invoice_number': 'INV-$n',
      'subscriber_id': subscriber,
      'subtotal': total,
      'total_amount': total,
      'paid_amount': total,
      'sale_date': iso(at),
      'created_at': iso(at),
      'updated_at': iso(at),
    });
    await database.db.insert('sale_items', <String, Object?>{
      'sale_id': id,
      'product_id': productId,
      'product_name': 'p',
      'quantity': qty,
      'unit_price': total / qty,
      'total': total,
      'created_at': iso(at),
    });
  }

  Future<int> member(DateTime registered) => database.db.insert('subscribers', <String, Object?>{
        'name': 'm',
        'registration_date': iso(registered),
        'created_at': iso(registered),
        'updated_at': iso(registered),
      });

  Future<void> subscription(int memberId, DateTime start, DateTime end) => database.db.insert('subscriptions', <String, Object?>{
        'subscriber_id': memberId,
        'amount': 100,
        'start_date': iso(start),
        'end_date': iso(end),
        'created_at': iso(start),
        'updated_at': iso(start),
      });

  test('monthly periods read sales, cost, expenses, stocktake and members', () async {
    final repo = KpiRepository(database, SettingsRepository(database));
    final now = DateTime(2026, 12, 20);
    final p = await product('rice', 10, 50); // مخزون 500 بالتكلفة
    await sale(1, DateTime(2026, 11, 5), p, 10, 300, subscriber: null);
    await sale(2, DateTime(2026, 12, 3), p, 20, 600);
    await sale(3, DateTime(2026, 12, 10), p, 10, 400);

    final accounting = AccountingRepository(database);
    await accounting.addExpense(Expense(category: ExpenseCategory.salaries, amount: 150, date: DateTime(2026, 12, 5)));
    await accounting.addExpense(Expense(category: ExpenseCategory.rent, amount: 100, date: DateTime(2026, 12, 1)));

    final take = await database.db.insert('stocktakes', <String, Object?>{
      'name': 'جرد',
      'status': 'completed',
      'created_at': iso(DateTime(2026, 12, 15)),
      'updated_at': iso(DateTime(2026, 12, 15)),
      'completed_at': iso(DateTime(2026, 12, 15)),
    });
    await database.db.insert('stocktake_items', <String, Object?>{
      'stocktake_id': take,
      'product_id': p,
      'product_name': 'rice',
      'expected_qty': 55,
      'counted_qty': 50,
      'created_at': iso(DateTime(2026, 12, 15)),
      'updated_at': iso(DateTime(2026, 12, 15)),
    });

    // عضوين نشطين أول ديسمبر: واحد جدد، والتاني انتهى 5 ديسمبر وما جددش.
    final a = await member(DateTime(2026, 10, 1));
    await subscription(a, DateTime(2026, 11, 10), DateTime(2026, 12, 10));
    await subscription(a, DateTime(2026, 12, 10), DateTime(2027, 1, 10));
    final b = await member(DateTime(2026, 10, 1));
    await subscription(b, DateTime(2026, 11, 5), DateTime(2026, 12, 5));

    final periods = await repo.monthlyPeriods(reference: DateTime(2026, 12, 1), months: 2, now: now);
    expect(periods.length, 2);
    final dec = periods.last;
    expect(dec.revenue, 1000);
    expect(dec.cogs, 300);
    expect(dec.salesCount, 2);
    expect(dec.previousRevenue, 300);
    expect(dec.laborCost, 150);
    expect(dec.rentCost, 100);
    expect(dec.totalExpenses, 250);
    expect(dec.shrinkValue, 50);
    expect(dec.inventoryValue, 500);
    expect(periods.first.inventoryValue, isNull);
    expect(dec.membersAtStart, 2);
    expect(dec.membersLost, 1);

    final health = evaluateKpis(businessType: 'supermarket', periods: periods);
    final shrink = health.results.firstWhere((r) => r.kpi.id == 'shrink_pct');
    expect(shrink.value, closeTo(5, 0.001));
    expect(shrink.status, KpiStatus.aboveMax);

    await repo.saveRanges(KpiRanges.empty.withRange('shrink_pct', const KpiRange(max: 6)));
    expect((await repo.loadRanges()).rangeFor(KpiCatalog.shrinkPct, 'supermarket').max, 6);
  });
}
