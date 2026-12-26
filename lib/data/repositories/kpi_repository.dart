import 'package:sqflite/sqflite.dart';

import '../../domain/kpi/kpi_catalog.dart';
import '../../services/accounting/ledger.dart';
import '../../services/analytics/kpi_engine.dart';
import '../../services/security/branch_scope.dart';
import '../database/app_database.dart';
import 'accounting_repository.dart';
import 'settings_repository.dart';

/// يجمع الأرقام الخام للمؤشرات من قاعدة البيانات المحلية لكل شهر.
class KpiRepository {
  KpiRepository(this._appDatabase, this._settings)
      : _accounting = AccountingRepository(_appDatabase);

  final AppDatabase _appDatabase;
  final SettingsRepository _settings;
  final AccountingRepository _accounting;

  Database get _db => _appDatabase.db;

  /// أيام السماح قبل اعتبار المشترك اللي انتهى اشتراكه «فاقد».
  static const int renewalGraceDays = 7;

  /// أيام قرب انتهاء الصلاحية اللي بتتحسب في مؤشر المخزون القريب من الانتهاء.
  static const int nearExpiryDays = 90;

  Future<KpiRanges> loadRanges() async =>
      KpiRanges.decode(await _settings.getString(kKpiRangesSetting));

  Future<void> saveRanges(KpiRanges ranges) => _settings.setValue(kKpiRangesSetting, ranges.encode());

  /// بيانات [months] شهر تنتهي بشهر [reference] (من الأقدم للأحدث).
  /// بيتحسب شهر زيادة قبلهم عشان نمو المبيعات. الشهر الجاري بيتحسب لحد [now].
  Future<List<KpiPeriodData>> monthlyPeriods({
    required DateTime reference,
    int months = 6,
    int? branchId,
    DateTime? now,
  }) async {
    final clock = now ?? DateTime.now();
    final branch = BranchScope.effectiveBranchId(branchId);
    final out = <KpiPeriodData>[];
    double? previous;
    if (months < 1) return out;
    for (var i = months; i >= 0; i--) {
      final start = DateTime(reference.year, reference.month - i, 1);
      var end = DateTime(start.year, start.month + 1, 1);
      if (end.isAfter(clock)) end = clock;
      if (!end.isAfter(start)) end = start.add(const Duration(days: 1));
      final isCurrent = i == 0;
      final data = await _period(start, end, branch, clock, previous, includeStock: isCurrent);
      previous = data.revenue;
      if (i < months) out.add(data);
    }
    return out;
  }

  String _branchClause(String column, int? branch, List<Object?> args) {
    if (branch == null) return '';
    args.add(branch);
    return ' AND ($column IS NULL OR $column = ?)';
  }

  Future<double> _sum(String sql, List<Object?> args) async {
    try {
      final rows = await _db.rawQuery(sql, args);
      if (rows.isEmpty) return 0;
      return ((rows.first.values.first as num?) ?? 0).toDouble();
    } catch (_) {
      return 0;
    }
  }

  Future<List<Map<String, Object?>>> _rows(String sql, List<Object?> args) async {
    try {
      return await _db.rawQuery(sql, args);
    } catch (_) {
      return const <Map<String, Object?>>[];
    }
  }

  Future<KpiPeriodData> _period(
    DateTime start,
    DateTime end,
    int? branch,
    DateTime clock,
    double? previousRevenue, {
    required bool includeStock,
  }) async {
    final from = start.toIso8601String();
    final to = end.toIso8601String();

    // المبيعات.
    final salesArgs = <Object?>[from, to];
    final salesBranch = _branchClause('branch_id', branch, salesArgs);
    final salesRows = await _rows(
      'SELECT COALESCE(SUM(total_amount - tax_amount), 0) AS revenue, COUNT(*) AS cnt FROM sales '
      "WHERE deleted_at IS NULL AND status = 'completed' AND sale_date >= ? AND sale_date < ?$salesBranch",
      salesArgs,
    );
    final revenue = salesRows.isEmpty ? 0.0 : ((salesRows.first['revenue'] as num?) ?? 0).toDouble();
    final salesCount = salesRows.isEmpty ? 0 : ((salesRows.first['cnt'] as num?) ?? 0).toInt();

    final itemArgs = <Object?>[from, to];
    final itemBranch = _branchClause('s.branch_id', branch, itemArgs);
    final itemRows = await _rows(
      'SELECT COALESCE(SUM(si.quantity * COALESCE(p.buy_price, 0)), 0) AS cogs, '
      'COALESCE(SUM(si.quantity), 0) AS qty FROM sale_items si '
      'INNER JOIN sales s ON s.id = si.sale_id LEFT JOIN products p ON p.id = si.product_id '
      "WHERE s.deleted_at IS NULL AND s.status = 'completed' AND s.sale_date >= ? AND s.sale_date < ?$itemBranch",
      itemArgs,
    );
    final cogs = itemRows.isEmpty ? 0.0 : ((itemRows.first['cogs'] as num?) ?? 0).toDouble();
    final itemsSold = itemRows.isEmpty ? 0.0 : ((itemRows.first['qty'] as num?) ?? 0).toDouble();

    // المبيعات المربوطة بعميل، ومنها عملاء اشتروا مرتين أو أكثر في آخر 180 يوم.
    final linkedArgs = <Object?>[from, to];
    final linkedBranch = _branchClause('branch_id', branch, linkedArgs);
    final linked = await _sum(
      'SELECT COALESCE(SUM(total_amount - tax_amount), 0) FROM sales '
      "WHERE deleted_at IS NULL AND status = 'completed' AND subscriber_id IS NOT NULL "
      'AND sale_date >= ? AND sale_date < ?$linkedBranch',
      linkedArgs,
    );
    final repeatArgs = <Object?>[from, to, end.subtract(const Duration(days: 180)).toIso8601String(), to];
    final repeatBranch = _branchClause('s.branch_id', branch, repeatArgs);
    final repeat = await _sum(
      'SELECT COALESCE(SUM(s.total_amount - s.tax_amount), 0) FROM sales s '
      "WHERE s.deleted_at IS NULL AND s.status = 'completed' AND s.subscriber_id IS NOT NULL "
      'AND s.sale_date >= ? AND s.sale_date < ? AND s.subscriber_id IN ('
      "SELECT subscriber_id FROM sales WHERE deleted_at IS NULL AND status = 'completed' "
      'AND subscriber_id IS NOT NULL AND sale_date >= ? AND sale_date < ? '
      'GROUP BY subscriber_id HAVING COUNT(*) >= 2)$repeatBranch',
      repeatArgs,
    );

    // المصروفات.
    var expenses = <Expense>[];
    try {
      expenses = await _accounting.listExpenses(branchId: branch, month: start);
    } catch (_) {}
    double sumOf(Set<ExpenseCategory> cats) => expenses
        .where((e) => e.countsInMonth && cats.contains(e.category))
        .fold<double>(0, (t, e) => t + e.amount);
    final counted = expenses.where((e) => e.countsInMonth).toList();
    final hasExpenses = counted.isNotEmpty;
    final total = counted.fold<double>(0, (t, e) => t + e.amount);

    // الجرد المكتمل في الفترة.
    final takeArgs = <Object?>[from, to];
    final takeBranch = _branchClause('branch_id', branch, takeArgs);
    final takes = await _rows(
      "SELECT id FROM stocktakes WHERE status = 'completed' AND completed_at >= ? AND completed_at < ?$takeBranch",
      takeArgs,
    );
    double? shrink;
    if (takes.isNotEmpty) {
      final ids = takes.map((r) => r['id']).toList();
      final marks = List<String>.filled(ids.length, '?').join(',');
      shrink = await _sum(
        'SELECT COALESCE(SUM(MAX(si.expected_qty - si.counted_qty, 0) * COALESCE(p.buy_price, 0)), 0) '
        'FROM stocktake_items si LEFT JOIN products p ON p.id = si.product_id '
        'WHERE si.stocktake_id IN ($marks)',
        ids,
      );
    }

    double? inventory;
    double? nearExpiry;
    if (includeStock) {
      inventory = await _inventoryValue(branch);
      nearExpiry = await _nearExpiryValue(branch, clock);
    }

    final members = await _members(start, end, branch, clock);
    final visits = await _visits(from, to, branch);
    final appointments = await _appointments(from, to, branch);
    final workshop = await _workshop(from, to, branch);
    final hotel = await _hotel(start, end, branch);
    final onlineArgs = <Object?>[from, to];
    final ob = _branchClause('branch_id', branch, onlineArgs);
    final online = await _rows(
      'SELECT COUNT(*) AS n, COALESCE(SUM(total_amount - tax_amount), 0) AS v FROM sales '
      "WHERE deleted_at IS NULL AND status = 'completed' AND order_type = 'online' AND sale_date >= ? AND sale_date < ?$ob",
      onlineArgs,
    );
    final viewsRaw = await _settings.getString(
      'store_views_${start.year}-${start.month.toString().padLeft(2, '0')}',
    );

    return KpiPeriodData(
      start: start,
      end: end,
      revenue: revenue,
      cogs: cogs,
      salesCount: salesCount,
      itemsSold: itemsSold,
      totalExpenses: total,
      laborCost: hasExpenses ? sumOf(<ExpenseCategory>{ExpenseCategory.salaries}) : null,
      rentCost: hasExpenses ? sumOf(<ExpenseCategory>{ExpenseCategory.rent}) : null,
      overheadCost: hasExpenses
          ? sumOf(<ExpenseCategory>{
              ExpenseCategory.rent,
              ExpenseCategory.electricity,
              ExpenseCategory.water,
              ExpenseCategory.internet,
              ExpenseCategory.maintenance,
            })
          : null,
      previousRevenue: previousRevenue,
      shrinkValue: shrink,
      inventoryValue: inventory,
      nearExpiryValue: nearExpiry,
      linkedRevenue: linked,
      repeatRevenue: repeat,
      membersAtStart: members?.atStart,
      membersLost: members?.lost,
      newMembersCohort: members?.cohort,
      newMembersLostEarly: members?.cohortLost,
      visits: visits?.visits,
      activeMembers: visits?.members,
      appointments: appointments,
      workshop: workshop,
      hotel: hotel,
      onlineOrders: online.isEmpty ? 0 : ((online.first['n'] as num?) ?? 0).toInt(),
      onlineRevenue: online.isEmpty ? 0 : ((online.first['v'] as num?) ?? 0).toDouble(),
      storeViews: int.tryParse(viewsRaw),
    );
  }

  Future<double?> _inventoryValue(int? branch) async {
    if (branch != null && branch > 0) {
      final rows = await _rows(
        'SELECT COALESCE(SUM(ps.quantity * p.buy_price), 0) AS v FROM product_stock ps '
        'INNER JOIN products p ON p.id = ps.product_id '
        'WHERE p.deleted_at IS NULL AND ps.quantity > 0 AND ps.branch_id = ?',
        <Object?>[branch],
      );
      if (rows.isNotEmpty) return ((rows.first['v'] as num?) ?? 0).toDouble();
    }
    return _sum(
      'SELECT COALESCE(SUM(stock * buy_price), 0) FROM products WHERE deleted_at IS NULL AND stock > 0',
      const <Object?>[],
    );
  }

  Future<double?> _nearExpiryValue(int? branch, DateTime clock) async {
    final args = <Object?>[clock.add(const Duration(days: nearExpiryDays)).toIso8601String()];
    final b = _branchClause('b.branch_id', branch, args);
    final rows = await _rows(
      'SELECT COUNT(*) AS n, COALESCE(SUM(b.quantity * p.buy_price), 0) AS v FROM product_batches b '
      'INNER JOIN products p ON p.id = b.product_id '
      'WHERE p.deleted_at IS NULL AND b.quantity > 0 AND b.expiry_date IS NOT NULL AND b.expiry_date <= ?$b',
      args,
    );
    final any = await _sum(
      'SELECT COUNT(*) FROM product_batches WHERE expiry_date IS NOT NULL',
      const <Object?>[],
    );
    if (any <= 0) return null; // المحل مش بيسجّل تواريخ صلاحية.
    if (rows.isEmpty) return 0;
    return ((rows.first['v'] as num?) ?? 0).toDouble();
  }

  Future<_MemberCounts?> _members(DateTime start, DateTime end, int? branch, DateTime clock) async {
    final from = start.toIso8601String();
    final to = end.toIso8601String();
    final grace = clock.subtract(const Duration(days: renewalGraceDays)).toIso8601String();
    final args = <Object?>[to, grace, from, from, to];
    final b = _branchClause('m.branch_id', branch, args);
    final rows = await _rows(
      'SELECT COUNT(*) AS base, COALESCE(SUM(CASE WHEN julianday(last_end) < julianday(?) '
      'AND julianday(last_end) <= julianday(?) THEN 1 ELSE 0 END), 0) AS lost FROM ('
      'SELECT s.subscriber_id, MAX(s.end_date) AS last_end, '
      'SUM(CASE WHEN julianday(s.start_date) <= julianday(?) AND julianday(s.end_date) >= julianday(?) '
      'THEN 1 ELSE 0 END) AS active_at_start '
      'FROM subscriptions s INNER JOIN subscribers m ON m.id = s.subscriber_id '
      'WHERE s.deleted_at IS NULL AND m.deleted_at IS NULL AND julianday(s.start_date) < julianday(?)$b '
      'GROUP BY s.subscriber_id) WHERE active_at_start > 0',
      args,
    );
    // الأعضاء الجدد اللي سجلوا من 90 لـ 180 يوم قبل نهاية الفترة، ومين منهم ما جددش بعد أول 90 يوم.
    final cohortFrom = end.subtract(const Duration(days: 180)).toIso8601String();
    final cohortTo = end.subtract(const Duration(days: 90)).toIso8601String();
    final cArgs = <Object?>[grace, cohortFrom, cohortTo];
    final cb = _branchClause('m.branch_id', branch, cArgs);
    final cohort = await _rows(
      'SELECT COUNT(*) AS n, COALESCE(SUM(CASE WHEN julianday(last_end) < julianday(reg) + 90 '
      'AND julianday(last_end) <= julianday(?) THEN 1 ELSE 0 END), 0) AS lost FROM ('
      'SELECT m.id, m.registration_date AS reg, MAX(s.end_date) AS last_end '
      'FROM subscribers m INNER JOIN subscriptions s ON s.subscriber_id = m.id AND s.deleted_at IS NULL '
      'WHERE m.deleted_at IS NULL AND julianday(m.registration_date) >= julianday(?) '
      'AND julianday(m.registration_date) < julianday(?)$cb GROUP BY m.id)',
      cArgs,
    );
    if (rows.isEmpty && cohort.isEmpty) return null;
    final base = rows.isEmpty ? 0 : ((rows.first['base'] as num?) ?? 0).toInt();
    final lost = rows.isEmpty ? 0 : ((rows.first['lost'] as num?) ?? 0).toInt();
    final n = cohort.isEmpty ? 0 : ((cohort.first['n'] as num?) ?? 0).toInt();
    final nLost = cohort.isEmpty ? 0 : ((cohort.first['lost'] as num?) ?? 0).toInt();
    if (base == 0 && n == 0) return null;
    return _MemberCounts(atStart: base, lost: lost, cohort: n, cohortLost: nLost);
  }

  Future<AppointmentCounts?> _appointments(String from, String to, int? branch) async {
    final args = <Object?>[from, to];
    final b = _branchClause('a.branch_id', branch, args);
    final rows = await _rows(
      'SELECT COUNT(*) AS total, '
      "COALESCE(SUM(CASE WHEN a.status = 'no_show' THEN 1 ELSE 0 END), 0) AS no_show, "
      "COALESCE(SUM(CASE WHEN a.status = 'cancelled' THEN 1 ELSE 0 END), 0) AS cancelled, "
      "COALESCE(SUM(CASE WHEN a.status = 'completed' THEN 1 ELSE 0 END), 0) AS completed, "
      "COALESCE(SUM(CASE WHEN a.source = 'online' THEN 1 ELSE 0 END), 0) AS online, "
      "COALESCE(SUM(CASE WHEN a.status = 'completed' THEN (julianday(a.end_at) - julianday(a.start_at)) * 1440 ELSE 0 END), 0) AS served, "
      "COALESCE(SUM(CASE WHEN a.status = 'completed' AND EXISTS (SELECT 1 FROM appointments n WHERE n.deleted_at IS NULL "
      'AND n.id <> a.id AND julianday(n.start_at) > julianday(a.start_at) '
      'AND julianday(n.created_at) <= julianday(a.end_at) + 1 '
      'AND ((a.subscriber_id IS NOT NULL AND n.subscriber_id = a.subscriber_id) '
      "OR (a.customer_phone IS NOT NULL AND a.customer_phone <> '' AND n.customer_phone = a.customer_phone) "
      'OR (a.subscriber_id IS NULL AND a.customer_phone IS NULL AND n.customer_name = a.customer_name))) '
      'THEN 1 ELSE 0 END), 0) AS rebooked '
      'FROM appointments a WHERE a.deleted_at IS NULL AND a.start_at >= ? AND a.start_at < ?$b',
      args,
    );
    if (rows.isEmpty) return null;
    final r = rows.first;
    final total = ((r['total'] as num?) ?? 0).toInt();
    if (total == 0) return null;
    // الوقت المتاح: لكل موظف في كل يوم عنده فيه مواعيد، ساعات العمل المضبوطة.
    final dayArgs = <Object?>[from, to];
    final db = _branchClause('branch_id', branch, dayArgs);
    final staffDays = await _sum(
      'SELECT COUNT(*) FROM (SELECT DISTINCT employee_id, substr(start_at, 1, 10) FROM appointments '
      'WHERE deleted_at IS NULL AND employee_id IS NOT NULL AND start_at >= ? AND start_at < ?$db)',
      dayArgs,
    );
    final hours = await _settings.getDouble('appt_staff_hours', fallback: 8);
    return AppointmentCounts(
      total: total,
      noShow: ((r['no_show'] as num?) ?? 0).toInt(),
      cancelled: ((r['cancelled'] as num?) ?? 0).toInt(),
      completed: ((r['completed'] as num?) ?? 0).toInt(),
      online: ((r['online'] as num?) ?? 0).toInt(),
      rebooked: ((r['rebooked'] as num?) ?? 0).toInt(),
      servedMinutes: ((r['served'] as num?) ?? 0).toDouble(),
      availableMinutes: staffDays * hours * 60,
    );
  }

  Future<WorkshopCounts?> _workshop(String from, String to, int? branch) async {
    final args = <Object?>[from, to];
    final b = _branchClause('o.branch_id', branch, args);
    final rows = await _rows(
      'SELECT COUNT(DISTINCT o.id) AS delivered, '
      'COALESCE(SUM(i.quantity * i.unit_price), 0) AS revenue, '
      "COALESCE(SUM(CASE WHEN i.kind = 'labor' THEN i.quantity * i.unit_price ELSE 0 END), 0) AS labor, "
      "COALESCE(SUM(CASE WHEN i.kind = 'part' THEN i.quantity * i.unit_price ELSE 0 END), 0) AS parts, "
      "COALESCE(SUM(CASE WHEN i.kind = 'labor' THEN i.quantity ELSE 0 END), 0) AS hours, "
      "COALESCE(SUM(CASE WHEN i.kind = 'labor' THEN i.quantity * o.labor_rate ELSE 0 END), 0) AS posted, "
      'COUNT(DISTINCT CASE WHEN o.comeback_of IS NOT NULL THEN o.id END) AS comebacks, '
      'COUNT(DISTINCT o.technician_id) AS techs, '
      'COUNT(DISTINCT substr(o.delivered_at, 1, 10)) AS days '
      'FROM work_orders o LEFT JOIN work_order_items i ON i.work_order_id = o.id '
      "WHERE o.deleted_at IS NULL AND o.status = 'delivered' AND o.delivered_at >= ? AND o.delivered_at < ?$b",
      args,
    );
    if (rows.isEmpty) return null;
    final r = rows.first;
    final delivered = ((r['delivered'] as num?) ?? 0).toInt();
    if (delivered == 0) return null;
    final hours = await _settings.getDouble('ws_tech_hours', fallback: 8);
    final techs = ((r['techs'] as num?) ?? 0).toInt();
    final days = ((r['days'] as num?) ?? 0).toInt();
    return WorkshopCounts(
      delivered: delivered,
      revenue: ((r['revenue'] as num?) ?? 0).toDouble(),
      laborRevenue: ((r['labor'] as num?) ?? 0).toDouble(),
      partsRevenue: ((r['parts'] as num?) ?? 0).toDouble(),
      billedHours: ((r['hours'] as num?) ?? 0).toDouble(),
      postedRateHours: ((r['posted'] as num?) ?? 0).toDouble(),
      comebacks: ((r['comebacks'] as num?) ?? 0).toInt(),
      availableHours: techs * days * hours,
    );
  }

  Future<HotelCounts?> _hotel(DateTime start, DateTime end, int? branch) async {
    final roomArgs = <Object?>[];
    final rb = _branchClause('branch_id', branch, roomArgs);
    final rooms = await _sum('SELECT COUNT(*) FROM hotel_rooms WHERE deleted_at IS NULL$rb', roomArgs);
    if (rooms <= 0) return null;
    final from = DateTime(start.year, start.month, start.day);
    // آخر يوم داخل الفترة: الليلة اللي بتبدأ فيه محسوبة.
    var to = DateTime(end.year, end.month, end.day);
    if (end.isAfter(to)) to = to.add(const Duration(days: 1));
    final days = to.difference(from).inDays;
    if (days <= 0) return null;
    final f = from.toIso8601String();
    final t = to.toIso8601String();
    final args = <Object?>[t, f, t, f];
    final b = _branchClause('branch_id', branch, args);
    final rows = await _rows(
      'SELECT COALESCE(SUM(n), 0) AS nights, COALESCE(SUM(n * rate), 0) AS revenue FROM ('
      'SELECT rate, julianday(MIN(check_out, ?)) - julianday(MAX(check_in, ?)) AS n FROM room_bookings '
      "WHERE deleted_at IS NULL AND status IN ('checked_in', 'checked_out') AND check_in < ? AND check_out > ?$b) "
      'WHERE n > 0',
      args,
    );
    final nights = rows.isEmpty ? 0.0 : ((rows.first['nights'] as num?) ?? 0).toDouble();
    final revenue = rows.isEmpty ? 0.0 : ((rows.first['revenue'] as num?) ?? 0).toDouble();
    return HotelCounts(availableNights: rooms * days, soldNights: nights, roomRevenue: revenue);
  }

  Future<_VisitCounts?> _visits(String from, String to, int? branch) async {
    final args = <Object?>[from, to];
    final b = _branchClause('branch_id', branch, args);
    final rows = await _rows(
      'SELECT COUNT(*) AS v, COUNT(DISTINCT member_id) AS m FROM study_visits '
      'WHERE check_in_at >= ? AND check_in_at < ?$b',
      args,
    );
    if (rows.isEmpty) return null;
    final members = ((rows.first['m'] as num?) ?? 0).toInt();
    if (members == 0) return null;
    return _VisitCounts(visits: ((rows.first['v'] as num?) ?? 0).toInt(), members: members);
  }
}

class _MemberCounts {
  const _MemberCounts({required this.atStart, required this.lost, required this.cohort, required this.cohortLost});
  final int atStart;
  final int lost;
  final int cohort;
  final int cohortLost;
}

class _VisitCounts {
  const _VisitCounts({required this.visits, required this.members});
  final int visits;
  final int members;
}
