import 'package:sqflite/sqflite.dart';

import '../../services/accounting/ledger.dart';
import '../../services/security/branch_scope.dart';
import '../database/app_database.dart';
import '../../services/security/current_actor.dart';
import '../database/audit_triggers.dart';

/// مفاتيح تخزين بنود المصروفات في قاعدة البيانات.
const Map<ExpenseCategory, String> expenseCategoryKeys = <ExpenseCategory, String>{
  ExpenseCategory.electricity: 'electricity',
  ExpenseCategory.water: 'water',
  ExpenseCategory.rent: 'rent',
  ExpenseCategory.internet: 'internet',
  ExpenseCategory.salaries: 'salaries',
  ExpenseCategory.supplies: 'supplies',
  ExpenseCategory.maintenance: 'maintenance',
  ExpenseCategory.marketing: 'marketing',
  ExpenseCategory.other: 'other',
};

ExpenseCategory expenseCategoryFromKey(String? key) {
  for (final entry in expenseCategoryKeys.entries) {
    if (entry.value == key) return entry.key;
  }
  return ExpenseCategory.other;
}

const Map<ExpenseStatus, String> expenseStatusKeys = <ExpenseStatus, String>{
  ExpenseStatus.paid: 'paid',
  ExpenseStatus.pending: 'pending',
  ExpenseStatus.approved: 'approved',
  ExpenseStatus.rejected: 'rejected',
};

ExpenseStatus expenseStatusFromKey(String? key) {
  for (final entry in expenseStatusKeys.entries) {
    if (entry.value == key) return entry.key;
  }
  return ExpenseStatus.pending;
}

const Map<SalaryStatus, String> salaryStatusKeys = <SalaryStatus, String>{
  SalaryStatus.unpaid: 'unpaid',
  SalaryStatus.pendingApproval: 'pending_approval',
  SalaryStatus.approved: 'approved',
  SalaryStatus.rejected: 'rejected',
};

SalaryStatus salaryStatusFromKey(String? key) {
  for (final entry in salaryStatusKeys.entries) {
    if (entry.value == key) return entry.key;
  }
  return SalaryStatus.unpaid;
}

/// حركة رأس مال: افتتاحي (opening) / ضخ (injection) / مسحوبات المالك (withdrawal).
class CapitalMovement {
  const CapitalMovement({
    this.id,
    required this.type,
    required this.amount,
    required this.date,
    this.note,
    this.userId,
    this.userName,
  });

  final int? id;
  final String type;
  final double amount;
  final DateTime date;
  final String? note;

  /// المستخدم اللي سجّل حركة رأس المال.
  final int? userId;
  final String? userName;

  bool get isOpening => type == 'opening';
  bool get isWithdrawal => type == 'withdrawal';
  bool get isInjection => type == 'injection';

  factory CapitalMovement.fromMap(Map<String, Object?> map) => CapitalMovement(
        id: (map['id'] as num?)?.toInt(),
        type: (map['type'] as String?) ?? 'injection',
        amount: ((map['amount'] as num?) ?? 0).toDouble(),
        date: DateTime.tryParse((map['date'] as String?) ?? '') ?? DateTime.now(),
        note: map['note'] as String?,
        userId: (map['user_id'] as num?)?.toInt(),
        userName: map['user_name'] as String?,
      );
}

/// مستودع المحاسبة المحلي: مصروفات، مرتبات شهرية باعتماد المالية، وحركات رأس المال.
/// كل الجداول تُنشأ تلقائياً أول استخدام بـ CREATE TABLE IF NOT EXISTS.
class AccountingRepository {
  AccountingRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  bool _ready = false;

  Future<void> ensureTables() async {
    if (_ready) return;
    await _db.execute('''
      CREATE TABLE IF NOT EXISTS expenses (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        category TEXT NOT NULL,
        amount REAL NOT NULL,
        date TEXT NOT NULL,
        branch_id INTEGER,
        note TEXT,
        status TEXT NOT NULL DEFAULT 'paid',
        user_id INTEGER,
        user_name TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await _db.execute('''
      CREATE TABLE IF NOT EXISTS monthly_salaries (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        employee_id INTEGER NOT NULL,
        employee_name TEXT NOT NULL,
        month TEXT NOT NULL,
        amount REAL NOT NULL,
        status TEXT NOT NULL DEFAULT 'unpaid',
        branch_id INTEGER,
        note TEXT,
        user_id INTEGER,
        user_name TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        UNIQUE(employee_id, month)
      )
    ''');
    await _db.execute('''
      CREATE TABLE IF NOT EXISTS capital_movements (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        type TEXT NOT NULL,
        amount REAL NOT NULL,
        date TEXT NOT NULL,
        note TEXT,
        user_id INTEGER,
        user_name TEXT,
        created_at TEXT NOT NULL
      )
    ''');
    // قواعد قديمة: نضيف أعمدة الفاعل لو ناقصة.
    for (final table in <String>['expenses', 'monthly_salaries', 'capital_movements']) {
      for (final column in <String>['user_id INTEGER', 'user_name TEXT']) {
        final name = column.split(' ').first;
        final info = await _db.rawQuery('PRAGMA table_info($table)');
        if (!info.any((row) => row['name'] == name)) {
          await _db.execute('ALTER TABLE $table ADD COLUMN $column');
        }
      }
    }
    // مشغلات التدقيق لجداول المحاسبة (تُنشأ الآن بعد وجود الجداول).
    await AuditTriggers.ensure(_db);
    _ready = true;
  }

  // ---------- المصروفات ----------

  Future<List<Expense>> listExpenses({int? branchId, DateTime? month}) async {
    await ensureTables();
    final where = <String>[];
    final args = <Object?>[];
    final effectiveBranch = BranchScope.effectiveBranchId(branchId);
    if (effectiveBranch != null) {
      where.add('(branch_id IS NULL OR branch_id = ?)');
      args.add(effectiveBranch);
    }
    if (month != null) {
      final start = DateTime(month.year, month.month, 1);
      final end = DateTime(month.year, month.month + 1, 1);
      where.add('date >= ? AND date < ?');
      args.add(start.toIso8601String());
      args.add(end.toIso8601String());
    }
    final rows = await _db.query(
      'expenses',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args,
      orderBy: 'date DESC, id DESC',
      limit: 1000,
    );
    return rows.map(_expenseFromMap).toList();
  }

  Expense _expenseFromMap(Map<String, Object?> map) => Expense(
        id: (map['id'] as num?)?.toInt(),
        category: expenseCategoryFromKey(map['category'] as String?),
        amount: ((map['amount'] as num?) ?? 0).toDouble(),
        date: DateTime.tryParse((map['date'] as String?) ?? '') ?? DateTime.now(),
        branchId: (map['branch_id'] as num?)?.toInt(),
        note: map['note'] as String?,
        status: expenseStatusFromKey(map['status'] as String?),
        userId: (map['user_id'] as num?)?.toInt(),
        userName: map['user_name'] as String?,
      );

  Future<int> addExpense(Expense expense) async {
    await ensureTables();
    final scopedBranch = BranchScope.resolveWritableBranch(expense.branchId);
    final now = DateTime.now().toIso8601String();
    return _db.insert('expenses', <String, Object?>{
      ...CurrentActor.columns,
      'category': expenseCategoryKeys[expense.category] ?? 'other',
      'amount': expense.amount,
      'date': expense.date.toIso8601String(),
      'branch_id': scopedBranch,
      'note': expense.note,
      'status': expenseStatusKeys[expense.status] ?? 'paid',
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> updateExpenseStatus(int id, ExpenseStatus status) async {
    await ensureTables();
    await _db.update(
      'expenses',
      <String, Object?>{
        'status': expenseStatusKeys[status],
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> deleteExpense(int id) async {
    await ensureTables();
    await _db.delete('expenses', where: 'id = ?', whereArgs: <Object?>[id]);
  }

  // ---------- المرتبات الشهرية ----------

  String _monthKey(DateTime month) =>
      '${month.year}-${month.month.toString().padLeft(2, '0')}';

  DateTime _monthFromKey(String key) {
    final parts = key.split('-');
    final now = DateTime.now();
    if (parts.length < 2) return DateTime(now.year, now.month);
    final year = int.tryParse(parts[0]) ?? now.year;
    final month = int.tryParse(parts[1]) ?? 1;
    return DateTime(year, month);
  }

  Future<List<MonthlySalary>> listSalaries({int? branchId, DateTime? month}) async {
    await ensureTables();
    final where = <String>[];
    final args = <Object?>[];
    final effectiveBranch = BranchScope.effectiveBranchId(branchId);
    if (effectiveBranch != null) {
      where.add('(branch_id IS NULL OR branch_id = ?)');
      args.add(effectiveBranch);
    }
    if (month != null) {
      where.add('month = ?');
      args.add(_monthKey(month));
    }
    final rows = await _db.query(
      'monthly_salaries',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args,
      orderBy: 'employee_name ASC',
    );
    return rows.map(_salaryFromMap).toList();
  }

  MonthlySalary _salaryFromMap(Map<String, Object?> map) => MonthlySalary(
        employeeId: (map['employee_id'] as num?)?.toInt() ?? 0,
        employeeName: (map['employee_name'] as String?) ?? '',
        month: _monthFromKey((map['month'] as String?) ?? ''),
        amount: ((map['amount'] as num?) ?? 0).toDouble(),
        status: salaryStatusFromKey(map['status'] as String?),
        branchId: (map['branch_id'] as num?)?.toInt(),
        note: map['note'] as String?,
        userId: (map['user_id'] as num?)?.toInt(),
        userName: map['user_name'] as String?,
      );

  Future<void> _upsertSalaryRow(MonthlySalary salary) async {
    final now = DateTime.now().toIso8601String();
    await _db.insert(
      'monthly_salaries',
      <String, Object?>{
        ...CurrentActor.columns,
        'employee_id': salary.employeeId,
        'employee_name': salary.employeeName,
        'month': _monthKey(salary.month),
        'amount': salary.amount,
        'status': salaryStatusKeys[salary.status] ?? 'unpaid',
        'branch_id': salary.branchId,
        'note': salary.note,
        'created_at': now,
        'updated_at': now,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<MonthlySalary?> _salaryFor(int employeeId, DateTime month) async {
    final rows = await _db.query(
      'monthly_salaries',
      where: 'employee_id = ? AND month = ?',
      whereArgs: <Object?>[employeeId, _monthKey(month)],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _salaryFromMap(rows.first);
  }

  /// «اتصرفت الشهر ده»: المرتب يتحول مصروفاً مدفوعاً في نفس الشهر مباشرة.
  Future<MonthlySalary> paySalaryNow({
    required int employeeId,
    required String employeeName,
    required DateTime month,
    required double amount,
    int? branchId,
    String? note,
  }) async {
    await ensureTables();
    final base = MonthlySalary(
      employeeId: employeeId,
      employeeName: employeeName,
      month: month,
      amount: amount,
      branchId: branchId,
      note: note,
    );
    final decision = markSalaryPaid(base);
    await _upsertSalaryRow(decision.salary);
    final expense = decision.expense;
    if (expense != null) await addExpense(expense);
    return decision.salary;
  }

  /// لم تصرف: يُرسل طلب اعتماد للمالية ولا يدخل المصروفات.
  Future<MonthlySalary> requestSalary({
    required int employeeId,
    required String employeeName,
    required DateTime month,
    required double amount,
    int? branchId,
    String? note,
  }) async {
    await ensureTables();
    final base = MonthlySalary(
      employeeId: employeeId,
      employeeName: employeeName,
      month: month,
      amount: amount,
      branchId: branchId,
      note: note,
    );
    final decision = requestSalaryApproval(base);
    await _upsertSalaryRow(decision.salary);
    return decision.salary;
  }

  /// اعتماد المالية: يتحول مصروفاً معتمداً في نفس الشهر.
  Future<MonthlySalary?> approveSalaryRequest(int employeeId, DateTime month) async {
    await ensureTables();
    final current = await _salaryFor(employeeId, month);
    if (current == null) return null;
    final decision = approveSalary(current, approvedAt: month);
    await _upsertSalaryRow(decision.salary);
    final expense = decision.expense;
    if (expense != null) await addExpense(expense);
    return decision.salary;
  }

  /// رفض المالية: يبقى معلقاً ولا يدخل المصروفات.
  Future<MonthlySalary?> rejectSalaryRequest(int employeeId, DateTime month, {String? reason}) async {
    await ensureTables();
    final current = await _salaryFor(employeeId, month);
    if (current == null) return null;
    final decision = rejectSalary(current, reason: reason);
    await _upsertSalaryRow(decision.salary);
    return decision.salary;
  }

  // ---------- رأس المال ----------

  Future<List<CapitalMovement>> listCapitalMovements() async {
    await ensureTables();
    final rows = await _db.query('capital_movements', orderBy: 'date DESC, id DESC');
    return rows
        .map((row) => CapitalMovement.fromMap(Map<String, Object?>.from(row)))
        .toList();
  }

  Future<int> addCapitalMovement({
    required String type,
    required double amount,
    DateTime? date,
    String? note,
  }) async {
    await ensureTables();
    final when = date ?? DateTime.now();
    return _db.insert('capital_movements', <String, Object?>{
      ...CurrentActor.columns,
      'type': type,
      'amount': amount,
      'date': when.toIso8601String(),
      'note': note,
      'created_at': when.toIso8601String(),
    });
  }

  Future<void> deleteCapitalMovement(int id) async {
    await ensureTables();
    await _db.delete('capital_movements', where: 'id = ?', whereArgs: <Object?>[id]);
  }

  /// قيمة المخزون بالتكلفة من جدول المنتجات (الكمية × سعر الشراء).
  Future<double> inventoryCostValue() async {
    await ensureTables();
    try {
      final rows = await _db.rawQuery('SELECT SUM(stock * buy_price) AS total FROM products');
      if (rows.isEmpty) return 0;
      final value = rows.first['total'];
      return ((value as num?) ?? 0).toDouble();
    } catch (_) {
      return 0;
    }
  }

  /// يبني حساب رأس المال من الحركات المخزنة + قيمة المخزون الحالية.
  CapitalAccount buildCapitalAccount({
    required List<CapitalMovement> movements,
    double inventoryValue = 0,
  }) {
    var opening = 0.0;
    var injections = 0.0;
    var withdrawals = 0.0;
    for (final movement in movements) {
      if (movement.isOpening) {
        opening += movement.amount;
      } else if (movement.isWithdrawal) {
        withdrawals += movement.amount;
      } else {
        injections += movement.amount;
      }
    }
    return CapitalAccount(
      openingCapital: opening,
      injections: injections,
      withdrawals: withdrawals,
      inventoryValue: inventoryValue,
    );
  }

  /// ضخ رأس المال خلال شهر معين.
  double capitalInMonth(List<CapitalMovement> movements, DateTime month) {
    var total = 0.0;
    for (final movement in movements) {
      if (movement.isOpening || movement.isWithdrawal) continue;
      if (!sameMonth(movement.date, month)) continue;
      total += movement.amount;
    }
    return total;
  }

  /// مسحوبات المالك خلال شهر معين.
  double withdrawalsInMonth(List<CapitalMovement> movements, DateTime month) {
    var total = 0.0;
    for (final movement in movements) {
      if (!movement.isWithdrawal) continue;
      if (!sameMonth(movement.date, month)) continue;
      total += movement.amount;
    }
    return total;
  }
}
