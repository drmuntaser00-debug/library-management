import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/cheque_repository.dart';
import 'package:library_management/data/repositories/customer_group_repository.dart';
import 'package:library_management/data/repositories/license_repository.dart';
import 'package:library_management/data/repositories/product_repository.dart';
import 'package:library_management/data/repositories/report_builder_repository.dart';
import 'package:library_management/data/repositories/settings_repository.dart';
import 'package:library_management/data/repositories/shift_repository.dart';
import 'package:library_management/data/repositories/stocktake_repository.dart';
import 'package:library_management/data/repositories/supplier_docs_repository.dart';
import 'package:library_management/models/cheque_installment.dart';
import 'package:library_management/models/customer_group.dart';
import 'package:library_management/models/license_alert.dart';
import 'package:library_management/models/report_definition.dart';
import 'package:library_management/models/staff_shift.dart';
import 'package:library_management/models/supplier_docs.dart';
import 'package:library_management/services/security/app_lock_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase database;

  setUp(() async {
    database = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
  });

  tearDown(() async {
    await database.close();
  });

  test('schema v5 tables and columns are ensured at open', () async {
    final tables = await database.db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    final names = tables.map((r) => r['name'] as String).toSet();
    for (final table in <String>[
      'postdated_cheques',
      'customer_installments',
      'customer_groups',
      'campaign_messages',
      'stocktakes',
      'stocktake_items',
      'staff_shifts',
      'supplier_quotes',
      'supplier_returns',
      'license_alerts',
      'report_definitions',
    ]) {
      expect(names.contains(table), isTrue, reason: 'missing $table');
    }
    final productCols = await database.db.rawQuery('PRAGMA table_info(products)');
    expect(productCols.any((r) => r['name'] == 'image_url'), isTrue);
    final subscriberCols = await database.db.rawQuery('PRAGMA table_info(subscribers)');
    expect(subscriberCols.any((r) => r['name'] == 'group_id'), isTrue);
  });

  test('cheques: save, summary and status change', () async {
    final repo = ChequeRepository(database);
    final now = DateTime.now();
    final cheque = await repo.saveCheque(
      PostdatedCheque(
        partyName: 'أحمد',
        amount: 1000,
        dueDate: now.add(const Duration(days: 3)),
        createdAt: now,
        updatedAt: now,
      ),
    );
    expect(cheque.id, isNotNull);
    var summary = await repo.chequeSummary();
    expect(summary['incoming'], 1000);
    await repo.setChequeStatus(cheque.id!, 'cleared');
    summary = await repo.chequeSummary();
    expect(summary['incoming'], 0);
  });

  test('installments: partial payment then paid and overdue flag', () async {
    final repo = ChequeRepository(database);
    final now = DateTime.now();
    final inst = await repo.saveInstallment(
      CustomerInstallment(
        customerName: 'سارة',
        title: 'قسط سيارة',
        amount: 900,
        dueDate: now.subtract(const Duration(days: 3)),
        createdAt: now,
        updatedAt: now,
      ),
    );
    expect(inst.computedStatus, 'pending');
    var updated = await repo.payInstallment(inst.id!, 300);
    expect(updated.paidAmount, 300);
    expect(updated.remaining, 600);
    expect(updated.status, 'partial');
    expect(updated.isOverdue, isTrue);
    updated = await repo.payInstallment(inst.id!, 5000);
    expect(updated.paidAmount, 900);
    expect(updated.status, 'paid');
    expect(updated.remaining, 0);
  });

  test('customer groups: membership and campaign recipients', () async {
    final repo = CustomerGroupRepository(database);
    final now = DateTime.now().toIso8601String();
    final group = await repo.saveGroup(
      CustomerGroup(name: 'VIP', createdAt: DateTime.now(), updatedAt: DateTime.now()),
    );
    expect(group.id, isNotNull);
    await database.db.insert('subscribers', <String, Object?>{
      'name': 'علي',
      'phone': '01000000000',
      'status': 'active',
      'registration_date': now,
      'created_at': now,
      'updated_at': now,
      'group_id': group.id,
    });
    final members = await repo.membersOf(group.id!);
    expect(members.length, 1);
    expect(members.first.name, 'علي');
    final campaign = await repo.saveCampaign(
      CampaignMessage(
        name: 'خصم الشتاء',
        groupId: group.id,
        message: 'خصم 10% هذا الأسبوع',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),
    );
    final recipients = await repo.recipientsFor(groupId: campaign.groupId);
    expect(recipients.first.name, 'علي');
    final counts = await repo.groupCounts();
    expect(counts[group.id], 1);
    await repo.deleteGroup(group.id!);
    expect((await repo.membersOf(group.id!)).isEmpty, isTrue);
  });

  test('stocktake: snapshot, count, complete posts the variance', () async {
    final products = ProductRepository(database);
    final product = await products.create(name: 'أرز', sellPrice: 20, buyPrice: 10, stock: 10);
    final repo = StocktakeRepository(database, products);
    final take = await repo.create(name: 'جرد أول');
    final items = await repo.items(take.id!);
    expect(items.length, 1);
    expect(items.first.expectedQty, 10);
    await repo.setCount(take.id!, product.id!, 8);
    expect(await repo.countedItems(take.id!), 1);
    final completed = await repo.complete(take.id!);
    expect(completed!.status, 'completed');
    final refreshed = await products.getById(product.id!);
    expect(refreshed!.stock, 8);
  });

  test('shifts: hours, overnight and overlap detection', () async {
    final repo = ShiftRepository(database);
    final now = DateTime.now();
    final day = DateTime(2026, 12, 24);
    final first = await repo.save(
      StaffShift(
        employeeName: 'منى',
        shiftDate: day,
        startTime: '09:00',
        endTime: '17:00',
        createdAt: now,
        updatedAt: now,
      ),
    );
    expect(first.hours, 8);
    var threw = false;
    try {
      await repo.save(
        StaffShift(
          employeeName: 'منى',
          shiftDate: day,
          startTime: '16:00',
          endTime: '20:00',
          createdAt: now,
          updatedAt: now,
        ),
      );
    } catch (_) {
      threw = true;
    }
    expect(threw, isTrue);
    final nextDay = StaffShift(
      employeeName: 'منى',
      shiftDate: day.add(const Duration(days: 1)),
      startTime: '09:00',
      endTime: '17:00',
      createdAt: now,
      updatedAt: now,
    );
    expect(StaffShift.overlaps(first, nextDay), isFalse);
    final overnight = StaffShift(
      employeeName: 'سامي',
      shiftDate: day,
      startTime: '22:00',
      endTime: '02:00',
      createdAt: now,
      updatedAt: now,
    );
    expect(overnight.hours, 4);
  });

  test('supplier quotes compare cheapest first per product', () async {
    final repo = SupplierDocsRepository(database);
    final now = DateTime.now();
    await repo.saveQuote(
      SupplierQuote(
        supplierName: 'مورد أ',
        productName: 'سكر',
        unitPrice: 30,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.saveQuote(
      SupplierQuote(
        supplierName: 'مورد ب',
        productName: 'سكر',
        unitPrice: 25,
        createdAt: now,
        updatedAt: now,
      ),
    );
    final grouped = await repo.quotesByProduct();
    expect(grouped['سكر']!.length, 2);
    expect(grouped['سكر']!.first.unitPrice, 25);
    expect(grouped['سكر']!.first.supplierName, 'مورد ب');
    final ret = await repo.saveReturn(
      SupplierReturn(
        supplierName: 'مورد أ',
        productName: 'سكر',
        quantity: 2,
        unitCost: 30,
        createdAt: now,
        updatedAt: now,
      ),
    );
    expect(ret.total, 60);
    await repo.setReturnStatus(ret.id!, 'credited');
    final returns = await repo.listReturns(status: 'credited');
    expect(returns.length, 1);
  });

  test('license alerts flag items expiring within their reminder window', () async {
    final repo = LicenseRepository(database);
    final now = DateTime.now();
    await repo.saveAlert(
      LicenseAlert(
        title: 'رخصة المحل',
        expiresAt: now.add(const Duration(days: 5)),
        remindDays: 30,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.saveAlert(
      LicenseAlert(
        title: 'عقد الإيجار',
        kind: 'contract',
        expiresAt: now.add(const Duration(days: 300)),
        remindDays: 30,
        createdAt: now,
        updatedAt: now,
      ),
    );
    final soon = await repo.expiringSoon();
    expect(soon.length, 1);
    expect(soon.first.title, 'رخصة المحل');
  });

  test('report builder runs a grouped sales report', () async {
    final now = DateTime.now().toIso8601String();
    await database.db.insert('sales', <String, Object?>{
      'invoice_number': 'INV-1',
      'subtotal': 100,
      'discount': 0,
      'tax_amount': 0,
      'total_amount': 100,
      'paid_amount': 100,
      'remaining_amount': 0,
      'payment_method': 'cash',
      'status': 'completed',
      'order_type': 'dine_in',
      'order_status': 'completed',
      'sale_date': now,
      'created_at': now,
      'updated_at': now,
    });
    final repo = ReportBuilderRepository(database);
    final definition = ReportDefinition(
      name: 'مبيعات حسب الدفع',
      source: 'sales',
      columns: <String>['invoice_number', 'total_amount'],
      groupBy: 'payment_method',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    final result = await repo.run(definition);
    expect(result.rows.length, 1);
    expect(result.rows.first['group_key'], 'cash');
    expect(result.rows.first['total_amount'], 100);
    final saved = await repo.saveDefinition(definition);
    expect(saved.id, isNotNull);
    expect((await repo.listDefinitions()).length, 1);
  });

  test('app lock hashes the PIN, verifies it and can be disabled', () async {
    final lock = AppLockService(SettingsRepository(database));
    expect(await lock.isEnabled(), isFalse);
    await lock.setPin('1234');
    expect(await lock.isEnabled(), isTrue);
    expect(await lock.verifyPin('1234'), isTrue);
    expect(await lock.verifyPin('0000'), isFalse);
    await lock.disable();
    expect(await lock.isEnabled(), isFalse);
  });
}
