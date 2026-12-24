import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/data_exception.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/accounting_repository.dart';
import 'package:library_management/data/repositories/auth_repository.dart';
import 'package:library_management/data/repositories/branch_repository.dart';
import 'package:library_management/data/repositories/product_repository.dart';
import 'package:library_management/data/repositories/sales_repository.dart';
import 'package:library_management/data/repositories/settings_repository.dart';
import 'package:library_management/data/repositories/subscriber_repository.dart';
import 'package:library_management/domain/verticals/role_templates.dart';
import 'package:library_management/models/models.dart';
import 'package:library_management/services/accounting/ledger.dart';
import 'package:library_management/services/security/branch_scope.dart';
import 'package:library_management/services/security/permissions.dart';
import 'package:library_management/state/branch_state.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

User _user(UserRole role, int? branchId, {int id = 99}) => User(
      id: id,
      username: 'u$id',
      passwordHash: 'h',
      passwordSalt: 's',
      role: role,
      branchId: branchId,
      isActive: true,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

void main() {
  sqfliteFfiInit();

  late AppDatabase database;
  late BranchRepository branchRepository;
  late AuthRepository authRepository;
  late ProductRepository productRepository;
  late SalesRepository salesRepository;
  late SubscriberRepository subscriberRepository;
  late AccountingRepository accountingRepository;
  late SettingsRepository settingsRepository;
  late Branch branchA;
  late Branch branchB;

  setUp(() async {
    BranchScope.clear();
    database = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    branchRepository = BranchRepository(database);
    authRepository = AuthRepository(database);
    productRepository = ProductRepository(database);
    salesRepository = SalesRepository(database);
    subscriberRepository = SubscriberRepository(database);
    accountingRepository = AccountingRepository(database);
    settingsRepository = SettingsRepository(database);
    branchA = await branchRepository.create(name: 'فرع أ');
    branchB = await branchRepository.create(name: 'فرع ب');
  });

  tearDown(() async {
    BranchScope.clear();
    await database.close();
  });

  group('roles and permissions', () {
    test('branch_manager role exists, has admin permissions minus user management', () {
      expect(UserRole.fromString('branch_manager'), UserRole.branch_manager);
      expect(roleLabel(UserRole.branch_manager, 'ar'), 'مدير فرع');
      final permissions = permissionsForRole(UserRole.branch_manager);
      expect(permissions.contains(AppPermission.manageSales), isTrue);
      expect(permissions.contains(AppPermission.viewReports), isTrue);
      expect(permissions.contains(AppPermission.manageUsers), isFalse);
      expect(UserRole.branch_manager.isGeneralManager, isFalse);
      expect(UserRole.admin.isGeneralManager, isTrue);
      expect(UserRole.superAdmin.isGeneralManager, isTrue);
    });

    test('user role and branch are persisted and readable', () async {
      final user = await authRepository.createUser(
        username: 'manager_a',
        password: 'secret123',
        role: UserRole.branch_manager,
        branchId: branchA.id,
      );
      expect(user.branchId, branchA.id);
      final loaded = await authRepository.getById(user.id!);
      expect(loaded?.branchId, branchA.id);
      expect(loaded?.role, UserRole.branch_manager);
      await authRepository.updateBranch(user.id!, branchB.id);
      expect((await authRepository.getById(user.id!))?.branchId, branchB.id);
    });
  });

  group('BranchScope helpers', () {
    test('general manager sees every branch; restricted user only their own', () {
      final branches = <Branch>[branchA, branchB];
      final gm = _user(UserRole.admin, null);
      final manager = _user(UserRole.branch_manager, branchA.id);
      expect(BranchScope.allowedBranches(gm, branches).length, 2);
      expect(BranchScope.allowedBranches(manager, branches).map((b) => b.id), <int?>[branchA.id]);
      expect(BranchScope.fixedBranchId(gm, branches), isNull);
      expect(BranchScope.fixedBranchId(manager, branches), branchA.id);
    });

    test('single branch binds everyone to it', () {
      final only = <Branch>[branchA];
      final employee = _user(UserRole.employee, null);
      expect(BranchScope.allowedBranches(employee, only).map((b) => b.id), <int?>[branchA.id]);
      expect(BranchScope.fixedBranchId(employee, only), branchA.id);
    });
  });

  group('data scoping (read/write)', () {
    late Product productA;
    late Product productB;
    late Subscriber subscriberA;
    late Subscriber subscriberB;

    setUp(() async {
      productA = await productRepository.create(
        name: 'منتج أ',
        sellPrice: 10,
        stock: 5,
        branchId: branchA.id,
      );
      productB = await productRepository.create(
        name: 'منتج ب',
        sellPrice: 20,
        stock: 7,
        branchId: branchB.id,
      );
      subscriberA = await subscriberRepository.createSubscriber(
        name: 'عضو أ',
        branchId: branchA.id,
      );
      subscriberB = await subscriberRepository.createSubscriber(
        name: 'عضو ب',
        branchId: branchB.id,
      );
    });

    test('branch manager reads only their branch', () async {
      final managerA = _user(UserRole.branch_manager, branchA.id);
      BranchScope.setSession(managerA, <Branch>[branchA, branchB]);

      // العملاء: يُرجَع عملاء فرعه فقط حتى لو طلب كل الفروع (null).
      final subs = await subscriberRepository.list();
      expect(subs.map((s) => s.id), contains(subscriberA.id));
      expect(subs.map((s) => s.id), isNot(contains(subscriberB.id)));

      // المنتجات: مخزون فرعه فقط؛ منتج الفرع الآخر يظهر برصيد صفر.
      final products = await productRepository.list(branchId: branchB.id);
      final pA = products.firstWhere((p) => p.id == productA.id);
      final pB = products.firstWhere((p) => p.id == productB.id);
      expect(pA.stock, 5);
      expect(pB.stock, 0);

      // المبيعات: يطلب فرع B صراحةً فيُجبر على فرعه A.
      await salesRepository.createSale(
        items: <SaleItemDraft>[
          SaleItemDraft(
            productId: productA.id!,
            productName: productA.name,
            quantity: 1,
            unitPrice: productA.sellPrice,
          ),
        ],
        paidAmount: 10,
        branchId: branchA.id,
      );
      final sales = await salesRepository.listSales(branchId: branchB.id);
      expect(sales.length, 1);
      expect(sales.first.branchId, branchA.id);
    });

    test('branch manager cannot write to another branch', () async {
      final managerA = _user(UserRole.branch_manager, branchA.id);
      BranchScope.setSession(managerA, <Branch>[branchA, branchB]);

      await expectLater(
        salesRepository.createSale(
          items: <SaleItemDraft>[
            SaleItemDraft(
              productId: productB.id!,
              productName: productB.name,
              quantity: 1,
              unitPrice: productB.sellPrice,
            ),
          ],
          paidAmount: 20,
          branchId: branchB.id,
        ),
        throwsA(isA<DataException>()),
      );

      await expectLater(
        subscriberRepository.createSubscriber(name: 'عضو غريب', branchId: branchB.id),
        throwsA(isA<DataException>()),
      );

      await expectLater(
        productRepository.create(name: 'منتج غريب', branchId: branchB.id),
        throwsA(isA<DataException>()),
      );

      await expectLater(
        accountingRepository.addExpense(
          Expense(
            category: ExpenseCategory.rent,
            amount: 100,
            date: DateTime(2026, 12, 1),
            branchId: branchB.id,
          ),
        ),
        throwsA(isA<DataException>()),
      );
    });

    test('branch manager expenses are limited to their branch', () async {
      final managerA = _user(UserRole.branch_manager, branchA.id);
      BranchScope.setSession(managerA, <Branch>[branchA, branchB]);
      await accountingRepository.addExpense(
        Expense(
          category: ExpenseCategory.rent,
          amount: 50,
          date: DateTime(2026, 12, 1),
          branchId: branchA.id,
        ),
      );
      // مصروف فرع آخر موجود في القاعدة لا يظهر لمدير الفرع.
      await database.db.insert('expenses', <String, Object?>{
        'category': 'rent',
        'amount': 70,
        'date': DateTime(2026, 12, 1).toIso8601String(),
        'branch_id': branchB.id,
        'status': 'paid',
        'created_at': DateTime(2026, 12, 1).toIso8601String(),
        'updated_at': DateTime(2026, 12, 1).toIso8601String(),
      });
      final expenses = await accountingRepository.listExpenses();
      expect(expenses.map((e) => e.branchId).toSet(), <int?>{branchA.id});
    });

    test('general manager reads all and can write any branch', () async {
      final gm = _user(UserRole.admin, null);
      BranchScope.setSession(gm, <Branch>[branchA, branchB]);
      final subs = await subscriberRepository.list();
      expect(subs.length, 2);
      final saleA = await salesRepository.createSale(
        items: <SaleItemDraft>[
          SaleItemDraft(
            productId: productA.id!,
            productName: productA.name,
            quantity: 1,
            unitPrice: productA.sellPrice,
          ),
        ],
        paidAmount: 10,
        branchId: branchA.id,
      );
      final saleB = await salesRepository.createSale(
        items: <SaleItemDraft>[
          SaleItemDraft(
            productId: productB.id!,
            productName: productB.name,
            quantity: 1,
            unitPrice: productB.sellPrice,
          ),
        ],
        paidAmount: 20,
        branchId: branchB.id,
      );
      final allSales = await salesRepository.listSales();
      expect(allSales.length, 2);
      expect(saleA.branchId, branchA.id);
      expect(saleB.branchId, branchB.id);
      // المدير العام يستطيع تصفية فرع محدد.
      final onlyB = await salesRepository.listSales(branchId: branchB.id);
      expect(onlyB.length, 1);
      expect(onlyB.first.branchId, branchB.id);
    });
  });

  group('BranchState locking', () {
    test('locks a branch user to their branch and hides the switcher', () async {
      final managerA = _user(UserRole.branch_manager, branchA.id);
      final state = BranchState(branchRepository, settingsRepository);
      await state.load();
      state.applyUserScope(managerA);
      expect(state.locked, isTrue);
      expect(state.currentBranchId, branchA.id);
      expect(state.visibleBranches.map((b) => b.id), <int?>[branchA.id]);
      expect(state.showBranchMenu, isFalse);
      expect(state.canSwitchBranch, isFalse);
      await state.select(branchB.id);
      expect(state.currentBranchId, branchA.id);
      await state.select(null);
      expect(state.currentBranchId, branchA.id);
    });

    test('general manager can switch and filter all branches', () async {
      final gm = _user(UserRole.admin, null);
      final state = BranchState(branchRepository, settingsRepository);
      await state.load();
      state.applyUserScope(gm);
      expect(state.locked, isFalse);
      expect(state.showBranchMenu, isTrue);
      expect(state.canSwitchBranch, isTrue);
      await state.select(branchB.id);
      expect(state.currentBranchId, branchB.id);
      await state.select(null);
      expect(state.currentBranchId, isNull);
    });

    test('single branch: auto-selected and switcher hidden for everyone', () async {
      final singleDb = await AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      try {
        final repo = BranchRepository(singleDb);
        final only = await repo.create(name: 'الفرع الوحيد');
        final settings = SettingsRepository(singleDb);
        final gm = _user(UserRole.admin, null);
        final state = BranchState(repo, settings);
        await state.load();
        state.applyUserScope(gm);
        expect(state.currentBranchId, only.id);
        expect(state.showBranchMenu, isFalse);
        expect(state.locked, isFalse);

        final employee = _user(UserRole.employee, null);
        state.applyUserScope(employee);
        expect(state.currentBranchId, only.id);
        expect(state.locked, isTrue);
        expect(state.showBranchMenu, isFalse);
      } finally {
        BranchScope.clear();
        await singleDb.close();
      }
    });
  });
}
