import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/models/models.dart';
import 'package:library_management/services/accounting/ledger.dart';
import 'package:library_management/services/security/permissions.dart';

Product _product(int id, {double buy = 40, double sell = 100}) => Product(
      id: id,
      name: 'P$id',
      buyPrice: buy,
      sellPrice: sell,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

Sale _sale({
  int id = 1,
  double total = 114,
  double tax = 14,
  double paid = 114,
  int? branchId,
  DateTime? date,
  String status = 'completed',
}) =>
    Sale(
      id: id,
      invoiceNumber: 'INV-$id',
      subtotal: total - tax,
      taxAmount: tax,
      totalAmount: total,
      paidAmount: paid,
      remainingAmount: total - paid,
      status: status,
      saleDate: date ?? DateTime(2026, 6, 10),
      branchId: branchId,
      createdAt: date ?? DateTime(2026, 6, 10),
      updatedAt: date ?? DateTime(2026, 6, 10),
    );

SaleItem _item(int saleId, int productId, double qty) => SaleItem(
      saleId: saleId,
      productId: productId,
      productName: 'P$productId',
      quantity: qty,
      unitPrice: 100,
      total: qty * 100,
      createdAt: DateTime(2026, 6, 10),
    );

void main() {
  final june = DateTime(2026, 6, 1);

  group('expenses', () {
    test('only paid or approved expenses count in the month', () {
      final expenses = <Expense>[
        Expense(category: ExpenseCategory.electricity, amount: 500, date: june),
        Expense(category: ExpenseCategory.water, amount: 200, date: june.add(const Duration(days: 3))),
        Expense(
          category: ExpenseCategory.rent,
          amount: 3000,
          date: june,
          status: ExpenseStatus.pending,
        ),
        Expense(
          category: ExpenseCategory.internet,
          amount: 300,
          date: june,
          status: ExpenseStatus.rejected,
        ),
        Expense(
          category: ExpenseCategory.maintenance,
          amount: 150,
          date: june,
          status: ExpenseStatus.approved,
        ),
      ];
      expect(totalExpenses(expenses), 850);
      expect(totalExpenses(expenses, category: ExpenseCategory.electricity), 500);
    });

    test('category breakdown explains where the money went', () {
      final breakdown = expensesByCategory(<Expense>[
        Expense(category: ExpenseCategory.electricity, amount: 500, date: june),
        Expense(category: ExpenseCategory.electricity, amount: 100, date: june),
        Expense(category: ExpenseCategory.salaries, amount: 4000, date: june),
      ]);
      expect(breakdown[ExpenseCategory.electricity], 600);
      expect(breakdown[ExpenseCategory.salaries], 4000);
    });

    test('month filter excludes other months', () {
      final expenses = <Expense>[
        Expense(category: ExpenseCategory.rent, amount: 3000, date: june),
        Expense(category: ExpenseCategory.rent, amount: 3000, date: DateTime(2026, 7, 1)),
      ];
      expect(totalExpenses(expensesInMonth(expenses, june)), 3000);
    });
  });

  group('salary approval', () {
    final salary = MonthlySalary(
      employeeId: 7,
      employeeName: 'أحمد',
      month: june,
      amount: 4000,
    );

    test('paying this month books the salary as a paid expense right away', () {
      final decision = markSalaryPaid(salary);
      expect(decision.countsAsExpense, isTrue);
      expect(decision.salary.status, SalaryStatus.approved);
      expect(decision.expense!.category, ExpenseCategory.salaries);
      expect(decision.expense!.status, ExpenseStatus.paid);
      expect(totalExpenses(<Expense>[decision.expense!]), 4000);
    });

    test('not paying keeps it out of the books until finance approves', () {
      final requested = requestSalaryApproval(salary);
      expect(requested.salary.status, SalaryStatus.pendingApproval);
      expect(requested.countsAsExpense, isFalse);
      expect(totalExpenses(<Expense>[if (requested.expense != null) requested.expense!]), 0);

      final approved = approveSalary(requested.salary, approvedAt: june.add(const Duration(days: 28)));
      expect(approved.salary.status, SalaryStatus.approved);
      expect(approved.expense!.status, ExpenseStatus.approved);
      expect(totalExpenses(<Expense>[approved.expense!]), 4000);
    });

    test('rejection leaves it pending and out of expenses', () {
      final requested = requestSalaryApproval(salary);
      final rejected = rejectSalary(requested.salary, reason: 'مبلغ غلط');
      expect(rejected.salary.status, SalaryStatus.rejected);
      expect(rejected.countsAsExpense, isFalse);
      expect(approvedSalariesTotal(<MonthlySalary>[rejected.salary], june), 0);
    });

    test('approved salaries total for the month only counts approvals', () {
      final paid = markSalaryPaid(salary).salary;
      final pending = requestSalaryApproval(
        MonthlySalary(employeeId: 8, employeeName: 'منى', month: june, amount: 3000),
      ).salary;
      expect(approvedSalariesTotal(<MonthlySalary>[paid, pending], june), 4000);
    });
  });

  group('income statement', () {
    final products = <Product>[_product(1, buy: 40), _product(2, buy: 10)];
    final sales = <Sale>[
      _sale(id: 1, total: 114, tax: 14),
      _sale(id: 2, total: 57, tax: 7, date: DateTime(2026, 6, 20)),
      _sale(id: 3, total: 999, tax: 99, status: 'cancelled'),
    ];
    final items = <SaleItem>[_item(1, 1, 1), _item(2, 2, 1)];

    test('revenue is net of tax, cogs from buy price, expenses subtracted', () {
      final statement = buildIncomeStatement(
        sales: sales,
        items: items,
        products: products,
        expenses: <Expense>[
          Expense(category: ExpenseCategory.rent, amount: 100, date: june),
          Expense(category: ExpenseCategory.internet, amount: 50, date: june),
        ],
        month: june,
      );
      expect(statement.revenue, 150); // 100 + 50 (بدون ضريبة وبدون فاتورة ملغاة)
      expect(statement.cogs, 50); // 40 + 10
      expect(statement.grossProfit, 100);
      expect(statement.operatingExpenses, 150);
      expect(statement.netProfit, -50);
      expect(statement.isProfitable, isFalse);
    });

    test('monthly series covers the requested window', () {
      final series = incomeStatementsByMonth(
        sales: sales,
        items: items,
        products: products,
        expenses: const <Expense>[],
        months: 3,
        reference: june,
      );
      expect(series.length, 3);
      expect(series['2026-06']!.revenue, 150);
      expect(series['2026-05']!.revenue, 0);
    });

    test('branch comparison splits revenue per branch', () {
      final byBranch = incomeStatementsByBranch(
        sales: <Sale>[
          _sale(id: 1, total: 114, tax: 14, branchId: 1),
          _sale(id: 2, total: 228, tax: 28, branchId: 2),
        ],
        items: <SaleItem>[_item(1, 1, 1), _item(2, 1, 2)],
        products: products,
        expenses: const <Expense>[],
        branchIds: <int>[1, 2],
        month: june,
      );
      expect(byBranch[1]!.revenue, 100);
      expect(byBranch[2]!.revenue, 200);
    });
  });

  group('capital and cash flow', () {
    test('capital = opening + injections + stock, equity net of withdrawals', () {
      const account = CapitalAccount(
        openingCapital: 50000,
        injections: 20000,
        withdrawals: 5000,
        inventoryValue: 30000,
      );
      expect(account.totalCapital, 100000);
      expect(account.ownerEquity, 95000);
    });

    test('cash flow separates money in from money out', () {
      final flow = buildCashFlow(
        sales: <Sale>[_sale(id: 1, total: 114, paid: 100), _sale(id: 2, total: 50, paid: 50)],
        expenses: <Expense>[
          Expense(category: ExpenseCategory.electricity, amount: 40, date: june),
        ],
        capitalInjections: 1000,
        withdrawals: 200,
        month: june,
      );
      expect(flow.collectedFromSales, 150);
      expect(flow.inflow, 1150);
      expect(flow.outflow, 240);
      expect(flow.net, 910);
    });
  });

  group('finance permissions', () {
    test('only manager and accountant see the money picture', () {
      expect(can(_user(UserRole.accountant), AppPermission.viewReports), isTrue);
      expect(can(_user(UserRole.accountant), AppPermission.viewDashboard), isTrue);
      expect(can(_user(UserRole.cashier), AppPermission.viewReports), isFalse);
      expect(can(_user(UserRole.kitchen), AppPermission.viewReports), isFalse);
      expect(can(_user(UserRole.admin), AppPermission.viewReports), isTrue);
    });
  });
}

User _user(UserRole role) => User(
      id: 1,
      username: 'u',
      passwordHash: 'h',
      passwordSalt: 's',
      role: role,
      isActive: true,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
