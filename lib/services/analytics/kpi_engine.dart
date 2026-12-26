import '../../domain/kpi/kpi_catalog.dart';

/// الأرقام الخام لفترة واحدة (عادة شهر) اللي بتتحسب منها المؤشرات.
/// القيمة null معناها «البيان مش متسجّل»، والصفر معناه «متسجّل وقيمته صفر».
class KpiPeriodData {
  const KpiPeriodData({
    required this.start,
    required this.end,
    this.revenue = 0,
    this.cogs = 0,
    this.salesCount = 0,
    this.itemsSold = 0,
    this.totalExpenses = 0,
    this.laborCost,
    this.rentCost,
    this.overheadCost,
    this.previousRevenue,
    this.shrinkValue,
    this.inventoryValue,
    this.nearExpiryValue,
    this.linkedRevenue = 0,
    this.repeatRevenue = 0,
    this.membersAtStart,
    this.membersLost,
    this.newMembersCohort,
    this.newMembersLostEarly,
    this.visits,
    this.activeMembers,
    this.appointments,
    this.workshop,
    this.hotel,
    this.onlineOrders = 0,
    this.onlineRevenue = 0,
    this.storeViews,
  });

  final DateTime start;
  final DateTime end;

  /// صافي المبيعات بدون الضريبة.
  final double revenue;
  final double cogs;
  final int salesCount;
  final double itemsSold;

  /// كل المصروفات التشغيلية المدفوعة أو المعتمدة في الفترة.
  final double totalExpenses;
  final double? laborCost;
  final double? rentCost;
  final double? overheadCost;
  final double? previousRevenue;

  /// قيمة العجز في جرد اكتمل خلال الفترة (بسعر الشراء).
  final double? shrinkValue;
  final double? inventoryValue;
  final double? nearExpiryValue;

  /// مبيعات مربوطة بعميل معروف، ومنها مبيعات عملاء اشتروا أكثر من مرة.
  final double linkedRevenue;
  final double repeatRevenue;

  final int? membersAtStart;
  final int? membersLost;
  final int? newMembersCohort;
  final int? newMembersLostEarly;
  final int? visits;
  final int? activeMembers;

  /// أرقام المواعيد في الفترة (لو النشاط بيستخدم المواعيد).
  final AppointmentCounts? appointments;

  /// أرقام أوامر الشغل المسلّمة في الفترة (للورش).
  final WorkshopCounts? workshop;

  /// ليالي الغرف المتاحة والمباعة وإيرادها (للفنادق).
  final HotelCounts? hotel;

  /// فواتير المتجر الأونلاين في الفترة، وزيارات صفحة المتجر (لو معروفة).
  final int onlineOrders;
  final double onlineRevenue;
  final int? storeViews;

  int get days {
    final d = end.difference(start).inHours / 24;
    return d < 1 ? 1 : d.round();
  }
}

/// أرقام المواعيد في فترة.
class AppointmentCounts {
  const AppointmentCounts({
    required this.total,
    required this.noShow,
    required this.cancelled,
    required this.completed,
    required this.online,
    required this.rebooked,
    required this.servedMinutes,
    required this.availableMinutes,
  });

  final int total;
  final int noShow;
  final int cancelled;
  final int completed;
  final int online;

  /// مواعيد منتهية حجز صاحبها الموعد التالي خلال 24 ساعة.
  final int rebooked;

  /// دقائق الخدمة الفعلية (المواعيد المنتهية) والدقائق المتاحة للموظفين.
  final double servedMinutes;
  final double availableMinutes;
}

/// أرقام أوامر الشغل المسلّمة في فترة.
class WorkshopCounts {
  const WorkshopCounts({
    required this.delivered,
    required this.revenue,
    required this.laborRevenue,
    required this.partsRevenue,
    required this.billedHours,
    required this.postedRateHours,
    required this.comebacks,
    required this.availableHours,
  });

  final int delivered;
  final double revenue;
  final double laborRevenue;
  final double partsRevenue;
  final double billedHours;

  /// مجموع (سعر الساعة المعلن × الساعات) لحساب متوسط السعر المعلن المرجّح.
  final double postedRateHours;
  final int comebacks;
  final double availableHours;
}

/// ليالي الغرف في فترة.
class HotelCounts {
  const HotelCounts({required this.availableNights, required this.soldNights, required this.roomRevenue});

  final double availableNights;
  final double soldNights;
  final double roomRevenue;
}

/// نتيجة مؤشر واحد في فترة.
class KpiResult {
  const KpiResult({
    required this.kpi,
    required this.value,
    required this.range,
    required this.status,
    this.isCustomRange = false,
    this.history = const <double?>[],
    this.detail,
  });

  final KpiDefinition kpi;
  final double? value;
  final KpiRange range;
  final KpiStatus status;
  final bool isCustomRange;

  /// قيم الأشهر السابقة من الأقدم للأحدث (آخرها الفترة الحالية).
  final List<double?> history;

  /// رقم مساعد للعرض (مثلاً مبيعات التعادل).
  final double? detail;

  bool get isOut => status == KpiStatus.belowMin || status == KpiStatus.aboveMax;
}

/// ملخص صحة المحل في الفترة.
class KpiHealth {
  const KpiHealth({required this.results});

  final List<KpiResult> results;

  Iterable<KpiResult> get judged =>
      results.where((r) => r.status == KpiStatus.inRange || r.isOut);
  int get inRange => results.where((r) => r.status == KpiStatus.inRange).length;
  int get outOfRange => results.where((r) => r.isOut).length;
  List<KpiResult> get alerts => results.where((r) => r.isOut).toList(growable: false);

  /// نسبة المؤشرات اللي جوه المدى من المؤشرات اللي ليها مدى وبيانات.
  double? get score {
    final total = judged.length;
    if (total == 0) return null;
    return inRange / total * 100;
  }
}

double? _pct(double? part, double whole) {
  if (part == null || whole <= 0) return null;
  return part / whole * 100;
}

/// مبيعات التعادل: المصروفات الثابتة ÷ نسبة هامش المساهمة (بعد تكلفة البضاعة).
double? breakEvenSales(KpiPeriodData d) {
  if (d.revenue <= 0) return null;
  final contribution = (d.revenue - d.cogs) / d.revenue;
  if (contribution <= 0) return null;
  return d.totalExpenses / contribution;
}

/// قيمة مؤشر واحد. null = البيانات غير كافية.
double? computeKpi(KpiDefinition kpi, KpiPeriodData d) {
  switch (kpi.id) {
    case 'cost_of_goods_pct':
      return d.cogs > 0 ? _pct(d.cogs, d.revenue) : null;
    case 'gross_margin':
      return d.revenue > 0 ? (d.revenue - d.cogs) / d.revenue * 100 : null;
    case 'net_margin':
      return d.revenue > 0 ? (d.revenue - d.cogs - d.totalExpenses) / d.revenue * 100 : null;
    case 'labor_pct':
      return d.laborCost != null && d.laborCost! > 0 ? _pct(d.laborCost, d.revenue) : null;
    case 'prime_cost_pct':
      if (d.cogs <= 0 || d.laborCost == null || d.laborCost! <= 0) return null;
      return _pct(d.cogs + d.laborCost!, d.revenue);
    case 'rent_pct':
      return d.rentCost != null && d.rentCost! > 0 ? _pct(d.rentCost, d.revenue) : null;
    case 'overhead_pct':
      return d.overheadCost != null && d.overheadCost! > 0 ? _pct(d.overheadCost, d.revenue) : null;
    case 'shrink_pct':
      return _pct(d.shrinkValue, d.revenue);
    case 'inventory_turnover':
      final inv = d.inventoryValue;
      if (inv == null || inv <= 0 || d.cogs <= 0) return null;
      return d.cogs / d.days * 365 / inv;
    case 'near_expiry_pct':
      final inv = d.inventoryValue;
      if (inv == null || inv <= 0 || d.nearExpiryValue == null) return null;
      return d.nearExpiryValue! / inv * 100;
    case 'avg_ticket':
      return d.salesCount > 0 ? d.revenue / d.salesCount : null;
    case 'items_per_sale':
      return d.salesCount > 0 ? d.itemsSold / d.salesCount : null;
    case 'sales_growth':
      final prev = d.previousRevenue;
      if (prev == null || prev <= 0) return null;
      return (d.revenue - prev) / prev * 100;
    case 'break_even_cover':
      final be = breakEvenSales(d);
      if (be == null || be <= 0) return null;
      return d.revenue / be * 100;
    case 'repeat_revenue_share':
      return d.linkedRevenue > 0 ? d.repeatRevenue / d.linkedRevenue * 100 : null;
    case 'member_churn':
      final base = d.membersAtStart;
      if (base == null || base <= 0 || d.membersLost == null) return null;
      return d.membersLost! / base * 100;
    case 'early_churn':
      final cohort = d.newMembersCohort;
      if (cohort == null || cohort <= 0 || d.newMembersLostEarly == null) return null;
      return d.newMembersLostEarly! / cohort * 100;
    case 'appt_no_show':
      final a = d.appointments;
      return a == null || a.total == 0 ? null : a.noShow / a.total * 100;
    case 'appt_cancel':
      final a = d.appointments;
      return a == null || a.total == 0 ? null : a.cancelled / a.total * 100;
    case 'staff_utilization':
      final a = d.appointments;
      return a == null || a.availableMinutes <= 0 ? null : a.servedMinutes / a.availableMinutes * 100;
    case 'rebook_rate':
      final a = d.appointments;
      return a == null || a.completed == 0 ? null : a.rebooked / a.completed * 100;
    case 'online_booking':
      final a = d.appointments;
      return a == null || a.total == 0 ? null : a.online / a.total * 100;
    case 'ws_aro':
      final w = d.workshop;
      return w == null || w.delivered == 0 ? null : w.revenue / w.delivered;
    case 'ws_elr':
      final w = d.workshop;
      if (w == null || w.billedHours <= 0 || w.postedRateHours <= 0) return null;
      return (w.laborRevenue / w.billedHours) / (w.postedRateHours / w.billedHours) * 100;
    case 'ws_tech_utilization':
      final w = d.workshop;
      return w == null || w.availableHours <= 0 ? null : w.billedHours / w.availableHours * 100;
    case 'ws_hours_per_ro':
      final w = d.workshop;
      return w == null || w.delivered == 0 || w.billedHours <= 0 ? null : w.billedHours / w.delivered;
    case 'ws_parts_labor':
      final w = d.workshop;
      return w == null || w.laborRevenue <= 0 ? null : w.partsRevenue / w.laborRevenue;
    case 'ws_comeback':
      final w = d.workshop;
      return w == null || w.delivered == 0 ? null : w.comebacks / w.delivered * 100;
    case 'hotel_occupancy':
      final h = d.hotel;
      return h == null || h.availableNights <= 0 ? null : h.soldNights / h.availableNights * 100;
    case 'hotel_adr':
      final h = d.hotel;
      return h == null || h.soldNights <= 0 ? null : h.roomRevenue / h.soldNights;
    case 'hotel_revpar':
      final h = d.hotel;
      return h == null || h.availableNights <= 0 ? null : h.roomRevenue / h.availableNights;
    case 'hotel_goppar':
      final h = d.hotel;
      if (h == null || h.availableNights <= 0 || d.revenue <= 0) return null;
      return (d.revenue - d.cogs - d.totalExpenses) / h.availableNights;
    case 'online_conversion':
      final views = d.storeViews;
      return views == null || views <= 0 ? null : d.onlineOrders / views * 100;
    case 'online_aov':
      return d.onlineOrders == 0 ? null : d.onlineRevenue / d.onlineOrders;
    case 'online_share':
      return d.onlineOrders == 0 || d.revenue <= 0 ? null : d.onlineRevenue / d.revenue * 100;
    case 'visits_per_member':
      final members = d.activeMembers;
      if (members == null || members <= 0 || d.visits == null) return null;
      return d.visits! / members;
  }
  return null;
}

/// يحسب كل مؤشرات النشاط للفترة الحالية مع اتجاه الأشهر السابقة.
/// [periods] من الأقدم للأحدث، وآخرها الفترة الحالية.
KpiHealth evaluateKpis({
  required String businessType,
  required List<KpiPeriodData> periods,
  KpiRanges ranges = KpiRanges.empty,
}) {
  if (periods.isEmpty) return const KpiHealth(results: <KpiResult>[]);
  final current = periods.last;
  final results = <KpiResult>[];
  for (final kpi in KpiCatalog.forBusiness(businessType)) {
    final history = <double?>[for (final p in periods) computeKpi(kpi, p)];
    final value = history.last;
    final range = ranges.rangeFor(kpi, businessType);
    results.add(KpiResult(
      kpi: kpi,
      value: value,
      range: range,
      status: range.check(value),
      isCustomRange: ranges.isCustom(kpi),
      history: history,
      detail: kpi.id == 'break_even_cover' ? breakEvenSales(current) : null,
    ));
  }
  // المؤشرات اللي بره المدى الأول، بعدين اللي ليها بيانات.
  int rank(KpiResult r) => r.isOut ? 0 : (r.status == KpiStatus.noData ? 2 : 1);
  final indexed = <int>[for (var i = 0; i < results.length; i++) i]
    ..sort((a, b) {
      final byRank = rank(results[a]).compareTo(rank(results[b]));
      return byRank != 0 ? byRank : a.compareTo(b);
    });
  return KpiHealth(results: <KpiResult>[for (final i in indexed) results[i]]);
}
