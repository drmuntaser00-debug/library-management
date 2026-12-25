import '../../models/models.dart';
import '../analytics/money_math.dart';
import '../../l10n/ui_strings.dart';

/// بنود المصروفات التشغيلية.
enum ExpenseCategory {
  electricity,
  water,
  rent,
  internet,
  salaries,
  supplies,
  maintenance,
  marketing,
  other,
}

Map<ExpenseCategory, String> get expenseCategoryLabelsAr => <ExpenseCategory, String>{
  ExpenseCategory.electricity: tr('exp_electricity'),
  ExpenseCategory.water: tr('exp_water'),
  ExpenseCategory.rent: tr('exp_rent'),
  ExpenseCategory.internet: tr('exp_internet'),
  ExpenseCategory.salaries: tr('exp_salaries'),
  ExpenseCategory.supplies: tr('exp_supplies'),
  ExpenseCategory.maintenance: tr('exp_maintenance'),
  ExpenseCategory.marketing: tr('exp_marketing'),
  ExpenseCategory.other: tr('exp_other'),
};

enum ExpenseStatus { paid, pending, approved, rejected }

/// مصروف تشغيلي (فاتورة كهرباء/إيجار/مرتب...).
class Expense {
  const Expense({
    this.id,
    required this.category,
    required this.amount,
    required this.date,
    this.branchId,
    this.note,
    this.status = ExpenseStatus.paid,
    this.userId,
    this.userName,
  });

  final int? id;
  final ExpenseCategory category;
  final double amount;
  final DateTime date;
  final int? branchId;
  final String? note;
  final ExpenseStatus status;

  /// المستخدم اللي سجّل المصروف.
  final int? userId;
  final String? userName;

  /// المصروف يحسب في الشهر إذا كان مدفوعاً أو معتمداً فقط.
  bool get countsInMonth => status == ExpenseStatus.paid || status == ExpenseStatus.approved;
}

/// مجموع المصروفات المحسوبة في فترة (مدفوعة أو معتمدة).
double totalExpenses(
  List<Expense> expenses, {
  ExpenseCategory? category,
  int? branchId,
}) {
  var total = 0.0;
  for (final expense in expenses) {
    if (!expense.countsInMonth) continue;
    if (category != null && expense.category != category) continue;
    if (branchId != null && expense.branchId != null && expense.branchId != branchId) continue;
    total += expense.amount;
  }
  return round2(total);
}

/// تفصيل المصروف حسب البند (لعرض «فلوسي رايحة فين»).
Map<ExpenseCategory, double> expensesByCategory(List<Expense> expenses) {
  final map = <ExpenseCategory, double>{};
  for (final expense in expenses) {
    if (!expense.countsInMonth) continue;
    map[expense.category] = (map[expense.category] ?? 0) + expense.amount;
  }
  return map.map((key, value) => MapEntry(key, round2(value)));
}

bool sameMonth(DateTime a, DateTime b) => a.year == b.year && a.month == b.month;

List<Expense> expensesInMonth(List<Expense> expenses, DateTime month) =>
    expenses.where((e) => sameMonth(e.date, month)).toList();

/// حالة مرتب شهر لموظف.
enum SalaryStatus { unpaid, pendingApproval, approved, rejected }

/// مرتب شهري: صاحب العمل يحدد المبلغ ويختار «مصروف الشهر ده» أم لا.
class MonthlySalary {
  const MonthlySalary({
    required this.employeeId,
    required this.employeeName,
    required this.month,
    required this.amount,
    this.status = SalaryStatus.unpaid,
    this.branchId,
    this.note,
    this.userId,
    this.userName,
  });

  final int employeeId;
  final String employeeName;
  final DateTime month;
  final double amount;
  final SalaryStatus status;
  final int? branchId;
  final String? note;

  /// المستخدم اللي عدّل/صرف المرتب.
  final int? userId;
  final String? userName;

  bool get isSettled => status == SalaryStatus.approved;
}

/// نتيجة إرسال/اعتماد المرتب: هل صار مصروفاً في الشهر؟
class SalaryDecision {
  const SalaryDecision({required this.salary, this.expense});

  final MonthlySalary salary;
  final Expense? expense;

  bool get countsAsExpense => expense != null;
}

/// الموظف/المالك يضغط «صرف الشهر ده»: يرجع مصروفاً مدفوعاً مباشرة.
SalaryDecision markSalaryPaid(MonthlySalary salary) => SalaryDecision(
      salary: MonthlySalary(
        employeeId: salary.employeeId,
        employeeName: salary.employeeName,
        month: salary.month,
        amount: salary.amount,
        status: SalaryStatus.approved,
        branchId: salary.branchId,
        note: salary.note,
      ),
      expense: Expense(
        category: ExpenseCategory.salaries,
        amount: salary.amount,
        date: salary.month,
        branchId: salary.branchId,
        note: salary.note ?? tr('note_salary', <String, Object>{'name': salary.employeeName}),
        status: ExpenseStatus.paid,
      ),
    );

/// لم يصرف: يُرسل طلب للرئيس/المالية (يبقى معلقاً ولا يدخل المصروفات).
SalaryDecision requestSalaryApproval(MonthlySalary salary) => SalaryDecision(
      salary: MonthlySalary(
        employeeId: salary.employeeId,
        employeeName: salary.employeeName,
        month: salary.month,
        amount: salary.amount,
        status: SalaryStatus.pendingApproval,
        branchId: salary.branchId,
        note: salary.note,
      ),
    );

/// اعتماد المالية: يتحول مصروفاً معتمداً في نفس الشهر.
SalaryDecision approveSalary(MonthlySalary salary, {DateTime? approvedAt}) => SalaryDecision(
      salary: MonthlySalary(
        employeeId: salary.employeeId,
        employeeName: salary.employeeName,
        month: salary.month,
        amount: salary.amount,
        status: SalaryStatus.approved,
        branchId: salary.branchId,
        note: salary.note,
      ),
      expense: Expense(
        category: ExpenseCategory.salaries,
        amount: salary.amount,
        date: approvedAt ?? salary.month,
        branchId: salary.branchId,
        note: salary.note ?? tr('note_salary', <String, Object>{'name': salary.employeeName}),
        status: ExpenseStatus.approved,
      ),
    );

/// رفض المالية: يبقى معلقاً ولا يدخل المصروفات.
SalaryDecision rejectSalary(MonthlySalary salary, {String? reason}) => SalaryDecision(
      salary: MonthlySalary(
        employeeId: salary.employeeId,
        employeeName: salary.employeeName,
        month: salary.month,
        amount: salary.amount,
        status: SalaryStatus.rejected,
        branchId: salary.branchId,
        note: reason ?? salary.note,
      ),
    );

/// إجمالي المرتبات التي دخلت مصروفات الشهر.
double approvedSalariesTotal(List<MonthlySalary> salaries, DateTime month) {
  var total = 0.0;
  for (final salary in salaries) {
    if (!sameMonth(salary.month, month)) continue;
    if (salary.status != SalaryStatus.approved) continue;
    total += salary.amount;
  }
  return round2(total);
}

/// رأس المال: افتتاحي + ضخ + قيمة مخزون المنتجات − مسحوبات المالك.
class CapitalAccount {
  const CapitalAccount({
    this.openingCapital = 0,
    this.injections = 0,
    this.withdrawals = 0,
    this.inventoryValue = 0,
  });

  final double openingCapital;
  final double injections;
  final double withdrawals;
  final double inventoryValue;

  double get totalCapital => round2(openingCapital + injections + inventoryValue);
  double get ownerEquity => round2(totalCapital - withdrawals);
}

/// قائمة الدخل: إيراد − تكلفة بضاعة مباعة = ربح إجمالي، − مصروفات تشغيل = صافي.
class IncomeStatement {
  const IncomeStatement({
    required this.revenue,
    required this.cogs,
    required this.operatingExpenses,
  });

  final double revenue;
  final double cogs;
  final double operatingExpenses;

  double get grossProfit => round2(revenue - cogs);
  double get netProfit => round2(grossProfit - operatingExpenses);
  double get grossMargin => revenue > 0 ? round2(grossProfit / revenue * 100) : 0;
  double get netMargin => revenue > 0 ? round2(netProfit / revenue * 100) : 0;
  bool get isProfitable => netProfit > 0;
}

IncomeStatement buildIncomeStatement({
  required List<Sale> sales,
  required List<SaleItem> items,
  required List<Product> products,
  required List<Expense> expenses,
  DateTime? month,
  int? branchId,
}) {
  final costByProduct = <int, double>{
    for (final product in products)
      if (product.id != null) product.id!: product.buyPrice,
  };

  var revenue = 0.0;
  for (final sale in sales) {
    if (sale.deletedAt != null || sale.status != 'completed') continue;
    if (month != null && !sameMonth(sale.saleDate, month)) continue;
    if (branchId != null && sale.branchId != null && sale.branchId != branchId) continue;
    revenue += sale.totalAmount - sale.taxAmount;
  }

  var cogs = 0.0;
  for (final item in items) {
    final productId = item.productId;
    if (productId == null) continue;
    cogs += (costByProduct[productId] ?? 0) * item.quantity;
  }
  if (month != null || branchId != null) {
    // عند التصفية الشهرية تُستخدم البنود المسقطة على نفس الفواتير المحسوبة.
    final countedSaleIds = <int>{
      for (final sale in sales)
        if (sale.id != null &&
            sale.deletedAt == null &&
            sale.status == 'completed' &&
            (month == null || sameMonth(sale.saleDate, month)) &&
            (branchId == null || sale.branchId == null || sale.branchId == branchId))
          sale.id!,
    };
    if (countedSaleIds.isNotEmpty) {
      cogs = 0;
      for (final item in items) {
        if (!countedSaleIds.contains(item.saleId)) continue;
        final productId = item.productId;
        if (productId == null) continue;
        cogs += (costByProduct[productId] ?? 0) * item.quantity;
      }
    }
  }

  final scopedExpenses = month == null && branchId == null
      ? totalExpenses(expenses)
      : totalExpenses(
          month == null ? expenses : expensesInMonth(expenses, month),
          branchId: branchId,
        );

  return IncomeStatement(
    revenue: round2(revenue),
    cogs: round2(cogs),
    operatingExpenses: round2(scopedExpenses),
  );
}

/// كشف حساب شهري متعدد الأشهر (آخر n شهر).
Map<String, IncomeStatement> incomeStatementsByMonth({
  required List<Sale> sales,
  required List<SaleItem> items,
  required List<Product> products,
  required List<Expense> expenses,
  int months = 6,
  DateTime? reference,
}) {
  final now = reference ?? DateTime.now();
  final out = <String, IncomeStatement>{};
  for (var i = months - 1; i >= 0; i--) {
    final month = DateTime(now.year, now.month - i, 1);
    final key = '${month.year}-${month.month.toString().padLeft(2, '0')}';
    out[key] = buildIncomeStatement(
      sales: sales,
      items: items,
      products: products,
      expenses: expenses,
      month: month,
    );
  }
  return out;
}

/// التدفق النقدي: داخل (مبيعات محصلة + ضخ رأس مال) وخارج (مصروفات + مسحوبات).
class CashFlowSummary {
  const CashFlowSummary({
    required this.inflow,
    required this.outflow,
    required this.collectedFromSales,
    required this.capitalIn,
    required this.expensesOut,
    required this.withdrawalsOut,
  });

  final double inflow;
  final double outflow;
  final double collectedFromSales;
  final double capitalIn;
  final double expensesOut;
  final double withdrawalsOut;

  double get net => round2(inflow - outflow);
}

CashFlowSummary buildCashFlow({
  required List<Sale> sales,
  required List<Expense> expenses,
  double capitalInjections = 0,
  double withdrawals = 0,
  DateTime? month,
}) {
  var collected = 0.0;
  for (final sale in sales) {
    if (sale.deletedAt != null || sale.status != 'completed') continue;
    if (month != null && !sameMonth(sale.saleDate, month)) continue;
    collected += sale.paidAmount;
  }
  final scopedExpenses = month == null ? totalExpenses(expenses) : totalExpenses(expensesInMonth(expenses, month));
  final inflow = collected + capitalInjections;
  final outflow = scopedExpenses + withdrawals;
  return CashFlowSummary(
    inflow: round2(inflow),
    outflow: round2(outflow),
    collectedFromSales: round2(collected),
    capitalIn: round2(capitalInjections),
    expensesOut: round2(scopedExpenses),
    withdrawalsOut: round2(withdrawals),
  );
}

/// مقارنة أداء الفروع في قائمة الدخل.
Map<int, IncomeStatement> incomeStatementsByBranch({
  required List<Sale> sales,
  required List<SaleItem> items,
  required List<Product> products,
  required List<Expense> expenses,
  required Iterable<int> branchIds,
  DateTime? month,
}) =>
    <int, IncomeStatement>{
      for (final branchId in branchIds)
        branchId: buildIncomeStatement(
          sales: sales,
          items: items,
          products: products,
          expenses: expenses,
          month: month,
          branchId: branchId,
        ),
    };
