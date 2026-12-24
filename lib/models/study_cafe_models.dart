import '../utils/type_parsers.dart';

/// كرسي / طاولة في مكتبة المذاكرة.
class StudySeat {
  const StudySeat({
    this.id,
    this.branchId,
    required this.code,
    this.name,
    this.kind = 'seat',
    this.status = 'free',
    this.currentMemberId,
    this.currentVisitId,
    this.sortOrder = 0,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.currentMemberName,
  });

  final int? id;
  final int? branchId;
  final String code;
  final String? name;
  final String kind;
  final String status;
  final int? currentMemberId;
  final int? currentVisitId;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final String? currentMemberName;

  bool get isOccupied => status == 'occupied';
  String get displayName => (name == null || name!.trim().isEmpty) ? code : '$code - $name';

  factory StudySeat.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return StudySeat(
      id: parseIntOrNull(map['id']),
      branchId: parseIntOrNull(map['branch_id']),
      code: (map['code'] as String?) ?? '',
      name: map['name'] as String?,
      kind: (map['kind'] as String?) ?? 'seat',
      status: (map['status'] as String?) ?? 'free',
      currentMemberId: parseIntOrNull(map['current_member_id']),
      currentVisitId: parseIntOrNull(map['current_visit_id']),
      sortOrder: parseInteger(map['sort_order']),
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
      deletedAt: parseDate(map['deleted_at']),
      currentMemberName: map['current_member_name'] as String?,
    );
  }
}

/// زيارة جلسة مذاكرة (من الدخول حتى الخروج).
class StudyVisit {
  const StudyVisit({
    this.id,
    this.branchId,
    required this.memberId,
    this.seatId,
    required this.checkInAt,
    this.checkOutAt,
    this.status = 'open',
    this.billingType = 'hourly',
    this.amount = 0,
    this.chargedToAccount = false,
    this.settled = false,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
    this.memberName,
    this.memberPhone,
    this.memberSubscriptionEnd,
    this.seatCode,
  });

  final int? id;
  final int? branchId;
  final int memberId;
  final int? seatId;
  final DateTime checkInAt;
  final DateTime? checkOutAt;
  final String status;
  final String billingType;
  final double amount;
  final bool chargedToAccount;
  final bool settled;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? memberName;
  final String? memberPhone;
  final DateTime? memberSubscriptionEnd;
  final String? seatCode;

  bool get isOpen => status == 'open';

  factory StudyVisit.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return StudyVisit(
      id: parseIntOrNull(map['id']),
      branchId: parseIntOrNull(map['branch_id']),
      memberId: parseInteger(map['member_id']),
      seatId: parseIntOrNull(map['seat_id']),
      checkInAt: parseDate(map['check_in_at']) ?? createdAt,
      checkOutAt: parseDate(map['check_out_at']),
      status: (map['status'] as String?) ?? 'open',
      billingType: (map['billing_type'] as String?) ?? 'hourly',
      amount: parseDouble(map['amount']),
      chargedToAccount: parseBool(map['charged_to_account']),
      settled: parseBool(map['settled']),
      notes: map['notes'] as String?,
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
      memberName: map['member_name'] as String?,
      memberPhone: map['member_phone'] as String?,
      memberSubscriptionEnd: parseDate(map['member_end_date']),
      seatCode: map['seat_code'] as String?,
    );
  }
}

/// حساب مفتوح (تاب) للمشترك على البوفيه/المطبخ.
class StudyTab {
  const StudyTab({
    this.id,
    this.branchId,
    required this.memberId,
    this.visitId,
    this.status = 'open',
    this.total = 0,
    this.paymentMethod,
    required this.openedAt,
    this.settledAt,
    required this.createdAt,
    required this.updatedAt,
    this.memberName,
  });

  final int? id;
  final int? branchId;
  final int memberId;
  final int? visitId;
  final String status;
  final double total;
  final String? paymentMethod;
  final DateTime openedAt;
  final DateTime? settledAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? memberName;

  bool get isOpen => status == 'open';

  factory StudyTab.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return StudyTab(
      id: parseIntOrNull(map['id']),
      branchId: parseIntOrNull(map['branch_id']),
      memberId: parseInteger(map['member_id']),
      visitId: parseIntOrNull(map['visit_id']),
      status: (map['status'] as String?) ?? 'open',
      total: parseDouble(map['total']),
      paymentMethod: map['payment_method'] as String?,
      openedAt: parseDate(map['opened_at']) ?? createdAt,
      settledAt: parseDate(map['settled_at']),
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
      memberName: map['member_name'] as String?,
    );
  }
}

class StudyTabItem {
  const StudyTabItem({
    this.id,
    required this.tabId,
    this.productId,
    required this.productName,
    this.barcode,
    this.quantity = 1,
    this.unitPrice = 0,
    this.total = 0,
    required this.createdAt,
  });

  final int? id;
  final int tabId;
  final int? productId;
  final String productName;
  final String? barcode;
  final double quantity;
  final double unitPrice;
  final double total;
  final DateTime createdAt;

  factory StudyTabItem.fromMap(Map<String, dynamic> map) {
    return StudyTabItem(
      id: parseIntOrNull(map['id']),
      tabId: parseInteger(map['tab_id']),
      productId: parseIntOrNull(map['product_id']),
      productName: (map['product_name'] as String?) ?? '',
      barcode: map['barcode'] as String?,
      quantity: parseDouble(map['quantity']),
      unitPrice: parseDouble(map['unit_price']),
      total: parseDouble(map['total']),
      createdAt: parseDate(map['created_at']) ?? DateTime.now(),
    );
  }
}

class StudyCamera {
  const StudyCamera({
    this.id,
    this.branchId,
    required this.name,
    required this.rtspUrl,
    this.hlsUrl,
    this.username,
    this.password,
    this.enabled = true,
    required this.createdAt,
    required this.updatedAt,
  });

  final int? id;
  final int? branchId;
  final String name;
  final String rtspUrl;
  final String? hlsUrl;
  final String? username;
  final String? password;
  final bool enabled;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory StudyCamera.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return StudyCamera(
      id: parseIntOrNull(map['id']),
      branchId: parseIntOrNull(map['branch_id']),
      name: (map['name'] as String?) ?? '',
      rtspUrl: (map['rtsp_url'] as String?) ?? '',
      hlsUrl: map['hls_url'] as String?,
      username: map['username'] as String?,
      password: map['password'] as String?,
      enabled: parseBool(map['enabled'] ?? 1),
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
    );
  }
}

/// أسعار الجلسة: زيارة بالساعة، يومي، شهري، وحد التحويل التلقائي لليومي.
class StudyRates {
  const StudyRates({
    this.hourlyRate = 20,
    this.dailyRate = 60,
    this.monthlyRate = 400,
    this.dailyThresholdMinutes = 120,
  });

  final double hourlyRate;
  final double dailyRate;
  final double monthlyRate;
  final int dailyThresholdMinutes;
}

/// نتيجة حساب فاتورة الزيارة.
class StudyBillingResult {
  const StudyBillingResult({
    required this.durationMinutes,
    required this.hours,
    required this.amount,
    required this.convertedToDaily,
    required this.billingType,
  });

  final int durationMinutes;
  final int hours;
  final double amount;
  final bool convertedToDaily;
  final String billingType;
}

/// إحصائيات تقارير مكتبة المذاكرة.
class StudyStats {
  const StudyStats({
    this.peakHours = const <int, int>{},
    this.averageStayMinutes = 0,
    this.totalVisits = 0,
    this.convertedVisits = 0,
    this.topItems = const <MapEntry<String, double>>[],
    this.openTabsCount = 0,
    this.openTabsTotal = 0,
    this.unpaidExitsCount = 0,
    this.unpaidExitsTotal = 0,
    this.openVisitsCount = 0,
    this.occupancyRate = 0,
  });

  final Map<int, int> peakHours;
  final double averageStayMinutes;
  final int totalVisits;
  final int convertedVisits;
  final List<MapEntry<String, double>> topItems;
  final int openTabsCount;
  final double openTabsTotal;
  final int unpaidExitsCount;
  final double unpaidExitsTotal;
  final int openVisitsCount;
  final double occupancyRate;

  int get peakHour {
    if (peakHours.isEmpty) return -1;
    return peakHours.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
  }
}
