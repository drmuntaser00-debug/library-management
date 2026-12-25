import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/accounting_repository.dart';
import 'package:library_management/data/repositories/audit_log_repository.dart';
import 'package:library_management/data/repositories/product_repository.dart';
import 'package:library_management/data/repositories/sales_repository.dart';
import 'package:library_management/models/models.dart';
import 'package:library_management/services/accounting/ledger.dart';
import 'package:library_management/services/security/current_actor.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase database;
  late AuditLogRepository audit;
  late ProductRepository products;
  late SalesRepository sales;
  late AccountingRepository accounting;

  setUp(() async {
    database = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    audit = AuditLogRepository(database);
    products = ProductRepository(database);
    sales = SalesRepository(database);
    accounting = AccountingRepository(database);
    await CurrentActor.setActor(database.db, userId: 1, userName: 'أحمد الكاشير');
  });

  tearDown(() async {
    CurrentActor.userId = null;
    CurrentActor.userName = null;
    await database.close();
  });

  test('invoice stores the cashier and the audit log records the actor', () async {
    final product = await products.create(name: 'قلم', stock: 10, sellPrice: 20);
    final sale = await sales.createSale(
      items: <SaleItemDraft>[
        SaleItemDraft(
          productId: product.id!,
          productName: product.name,
          quantity: 1,
          unitPrice: 20,
        ),
      ],
      paidAmount: 20,
    );
    expect(sale.userName, 'أحمد الكاشير');
    expect(sale.userId, 1);

    final rows = await database.db.query(
      'sales',
      where: 'id = ?',
      whereArgs: <Object?>[sale.id],
    );
    expect(rows.first['user_name'], 'أحمد الكاشير');
    expect(rows.first['user_id'], 1);

    final entries = await audit.list(entity: 'sales', userName: 'أحمد الكاشير');
    expect(entries, isNotEmpty);
    expect(entries.first.userName, 'أحمد الكاشير');
    expect(entries.first.userId, 1);
    expect(entries.first.entity, 'sales');
  });

  test('switching the actor attributes later operations to the new user', () async {
    await CurrentActor.setActor(database.db, userId: 2, userName: 'سارة المديرة');
    await accounting.addExpense(
      Expense(category: ExpenseCategory.rent, amount: 500, date: DateTime.now()),
    );
    final entries = await audit.list(entity: 'expenses');
    expect(entries, isNotEmpty);
    expect(entries.first.userName, 'سارة المديرة');
    final expenses = await accounting.listExpenses();
    expect(expenses.first.userName, 'سارة المديرة');
    expect(expenses.first.userId, 2);
  });

  test('user activity summary groups operations per user', () async {
    final product = await products.create(name: 'دفتر', stock: 5, sellPrice: 10);
    await sales.createSale(
      items: <SaleItemDraft>[
        SaleItemDraft(
          productId: product.id!,
          productName: product.name,
          quantity: 1,
          unitPrice: 10,
        ),
      ],
      paidAmount: 10,
    );
    await CurrentActor.setActor(database.db, userId: 2, userName: 'سارة المديرة');
    await accounting.addExpense(
      Expense(category: ExpenseCategory.electricity, amount: 120, date: DateTime.now()),
    );
    final summary = await audit.userActivity();
    final names = summary.map((s) => s.userName).toList();
    expect(names, contains('أحمد الكاشير'));
    expect(names, contains('سارة المديرة'));
    final ahmed = summary.firstWhere((s) => s.userName == 'أحمد الكاشير');
    expect(ahmed.total, greaterThan(0));
    expect(ahmed.inserts, greaterThan(0));
    final users = await audit.users();
    expect(users, contains('أحمد الكاشير'));
    expect(users, contains('سارة المديرة'));
  });

  test('audit triggers record update and delete with the acting user', () async {
    final product = await products.create(name: 'منتج', stock: 3, sellPrice: 5);
    await CurrentActor.setActor(database.db, userId: 3, userName: 'كريم');
    await products.adjustStock(
      productId: product.id!,
      type: 'adjustment',
      quantity: 1,
    );
    final expenseId = await accounting.addExpense(
      Expense(category: ExpenseCategory.supplies, amount: 75, date: DateTime.now()),
    );
    await CurrentActor.setActor(database.db, userId: 1, userName: 'أحمد الكاشير');
    await accounting.deleteExpense(expenseId);

    final productEntries = await audit.list(entity: 'products');
    expect(
      productEntries.any((e) => e.action == 'update' && e.userName == 'كريم'),
      isTrue,
    );
    final expenseEntries = await audit.list(entity: 'expenses');
    expect(
      expenseEntries.any((e) => e.action == 'delete' && e.userName == 'أحمد الكاشير'),
      isTrue,
    );
  });
}
