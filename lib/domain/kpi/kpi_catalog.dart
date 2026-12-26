import 'dart:convert';

/// وحدة قياس المؤشر.
enum KpiUnit { percent, times, money, count }

/// من أين جاء المدى الافتراضي للمؤشر. الأرقام الأمريكية والخليجية مرجع فقط،
/// والمحل يعدّل المدى لسوقه من شاشة المؤشرات.
enum KpiSource { egypt, gulf, us, rule, own }

/// حالة الرقم مقارنة بالمدى.
enum KpiStatus { inRange, belowMin, aboveMax, noRange, noData }

/// المدى الطبيعي: حد أدنى أو أعلى أو الاثنان. الحد الفارغ يعني «بلا حد».
class KpiRange {
  const KpiRange({this.min, this.max, this.source = KpiSource.own});

  final double? min;
  final double? max;
  final KpiSource source;

  bool get isSet => min != null || max != null;

  KpiStatus check(double? value) {
    if (value == null || value.isNaN || value.isInfinite) return KpiStatus.noData;
    if (!isSet) return KpiStatus.noRange;
    if (min != null && value < min!) return KpiStatus.belowMin;
    if (max != null && value > max!) return KpiStatus.aboveMax;
    return KpiStatus.inRange;
  }

  Map<String, Object?> toJson() => <String, Object?>{'min': min, 'max': max};

  static KpiRange? fromJson(Object? raw) {
    if (raw is! Map) return null;
    double? read(Object? v) => v is num ? v.toDouble() : null;
    return KpiRange(min: read(raw['min']), max: read(raw['max']));
  }
}

/// تعريف مؤشر: المعرّف، الوحدة، الأنشطة اللي يظهر فيها، والمدى الافتراضي لكل نشاط.
class KpiDefinition {
  const KpiDefinition({
    required this.id,
    required this.unit,
    required this.higherIsBetter,
    this.businessTypes = const <String>{},
    this.defaults = const <String, KpiRange>{},
  });

  final String id;
  final KpiUnit unit;
  final bool higherIsBetter;

  /// الأنشطة اللي يظهر فيها المؤشر. فارغة = كل الأنشطة.
  final Set<String> businessTypes;

  /// المدى الافتراضي حسب النشاط. المفتاح «*» لكل الأنشطة.
  final Map<String, KpiRange> defaults;

  bool appliesTo(String businessType) => businessTypes.isEmpty || businessTypes.contains(businessType);

  KpiRange defaultFor(String businessType) =>
      defaults[businessType] ?? defaults['*'] ?? const KpiRange(source: KpiSource.own);

  String get titleKey => 'kpi_$id';
  String get formulaKey => 'kpi_${id}_formula';
  String get lowKey => 'kpi_${id}_low';
  String get highKey => 'kpi_${id}_high';
}

const Set<String> _food = <String>{'restaurant', 'bakery'};
const Set<String> _goods = <String>{
  'supermarket',
  'retail',
  'fashion',
  'electronics',
  'wholesale',
  'library',
  'pharmacy',
};
const Set<String> _members = <String>{'gym', 'library', 'study_cafe', 'training'};
const Set<String> _appointments = <String>{'salon', 'clinic', 'services', 'training', 'gym'};

/// كتالوج المؤشرات. المدى الافتراضي من دراسة «أرقام البيزنس» (ديسمبر 2026):
/// المصري حيث وُجد، وإلا الخليجي أو الأمريكي مع وسم المصدر ليعدّله المحل.
class KpiCatalog {
  KpiCatalog._();

  static const KpiDefinition costOfGoods = KpiDefinition(
    id: 'cost_of_goods_pct',
    unit: KpiUnit.percent,
    higherIsBetter: false,
    businessTypes: _food,
    defaults: <String, KpiRange>{
      'restaurant': KpiRange(min: 28, max: 35, source: KpiSource.egypt),
      'bakery': KpiRange(min: 28, max: 35, source: KpiSource.us),
    },
  );

  static const KpiDefinition grossMargin = KpiDefinition(
    id: 'gross_margin',
    unit: KpiUnit.percent,
    higherIsBetter: true,
    businessTypes: <String>{..._goods, 'salon', 'services', 'auto_workshop'},
    defaults: <String, KpiRange>{
      'supermarket': KpiRange(min: 25, max: 30, source: KpiSource.us),
      'auto_workshop': KpiRange(min: 50, max: 60, source: KpiSource.us),
    },
  );

  static const KpiDefinition netMargin = KpiDefinition(
    id: 'net_margin',
    unit: KpiUnit.percent,
    higherIsBetter: true,
    defaults: <String, KpiRange>{
      'restaurant': KpiRange(min: 3, max: 9, source: KpiSource.us),
      'bakery': KpiRange(min: 5, max: 15, source: KpiSource.us),
      'supermarket': KpiRange(min: 1, max: 7, source: KpiSource.us),
      'salon': KpiRange(min: 12, max: 20, source: KpiSource.us),
      '*': KpiRange(min: 0, source: KpiSource.rule),
    },
  );

  static const KpiDefinition laborPct = KpiDefinition(
    id: 'labor_pct',
    unit: KpiUnit.percent,
    higherIsBetter: false,
    defaults: <String, KpiRange>{
      'restaurant': KpiRange(min: 25, max: 35, source: KpiSource.gulf),
      'bakery': KpiRange(min: 25, max: 35, source: KpiSource.us),
      'supermarket': KpiRange(max: 16.3, source: KpiSource.us),
      'pharmacy': KpiRange(max: 11, source: KpiSource.us),
    },
  );

  static const KpiDefinition primeCost = KpiDefinition(
    id: 'prime_cost_pct',
    unit: KpiUnit.percent,
    higherIsBetter: false,
    businessTypes: _food,
    defaults: <String, KpiRange>{
      'restaurant': KpiRange(min: 55, max: 65, source: KpiSource.gulf),
    },
  );

  static const KpiDefinition rentPct = KpiDefinition(
    id: 'rent_pct',
    unit: KpiUnit.percent,
    higherIsBetter: false,
    defaults: <String, KpiRange>{
      'restaurant': KpiRange(min: 6, max: 12, source: KpiSource.gulf),
    },
  );

  static const KpiDefinition overheadPct = KpiDefinition(
    id: 'overhead_pct',
    unit: KpiUnit.percent,
    higherIsBetter: false,
    businessTypes: <String>{'bakery'},
    defaults: <String, KpiRange>{
      'bakery': KpiRange(min: 15, max: 25, source: KpiSource.us),
    },
  );

  static const KpiDefinition shrinkPct = KpiDefinition(
    id: 'shrink_pct',
    unit: KpiUnit.percent,
    higherIsBetter: false,
    businessTypes: <String>{..._goods, ..._food},
    defaults: <String, KpiRange>{
      'supermarket': KpiRange(max: 3.9, source: KpiSource.us),
      'bakery': KpiRange(max: 7.3, source: KpiSource.us),
      'retail': KpiRange(max: 1.6, source: KpiSource.us),
      'fashion': KpiRange(max: 1.6, source: KpiSource.us),
      'electronics': KpiRange(max: 1.6, source: KpiSource.us),
    },
  );

  static const KpiDefinition inventoryTurnover = KpiDefinition(
    id: 'inventory_turnover',
    unit: KpiUnit.times,
    higherIsBetter: true,
    businessTypes: _goods,
    defaults: <String, KpiRange>{
      'supermarket': KpiRange(min: 16, source: KpiSource.us),
      'pharmacy': KpiRange(min: 10, source: KpiSource.us),
    },
  );

  static const KpiDefinition nearExpiry = KpiDefinition(
    id: 'near_expiry_pct',
    unit: KpiUnit.percent,
    higherIsBetter: false,
    businessTypes: <String>{'pharmacy', 'supermarket', 'bakery'},
  );

  static const KpiDefinition avgTicket = KpiDefinition(
    id: 'avg_ticket',
    unit: KpiUnit.money,
    higherIsBetter: true,
  );

  static const KpiDefinition itemsPerSale = KpiDefinition(
    id: 'items_per_sale',
    unit: KpiUnit.count,
    higherIsBetter: true,
    businessTypes: <String>{..._goods, ..._food},
  );

  static const KpiDefinition salesGrowth = KpiDefinition(
    id: 'sales_growth',
    unit: KpiUnit.percent,
    higherIsBetter: true,
    defaults: <String, KpiRange>{'*': KpiRange(min: 0, source: KpiSource.rule)},
  );

  static const KpiDefinition breakEvenCover = KpiDefinition(
    id: 'break_even_cover',
    unit: KpiUnit.percent,
    higherIsBetter: true,
    defaults: <String, KpiRange>{'*': KpiRange(min: 100, source: KpiSource.rule)},
  );

  static const KpiDefinition repeatRevenue = KpiDefinition(
    id: 'repeat_revenue_share',
    unit: KpiUnit.percent,
    higherIsBetter: true,
  );

  static const KpiDefinition memberChurn = KpiDefinition(
    id: 'member_churn',
    unit: KpiUnit.percent,
    higherIsBetter: false,
    businessTypes: _members,
    defaults: <String, KpiRange>{
      'gym': KpiRange(max: 4, source: KpiSource.us),
    },
  );

  static const KpiDefinition earlyChurn = KpiDefinition(
    id: 'early_churn',
    unit: KpiUnit.percent,
    higherIsBetter: false,
    businessTypes: _members,
    defaults: <String, KpiRange>{
      'gym': KpiRange(max: 20, source: KpiSource.us),
    },
  );

  static const KpiDefinition apptNoShow = KpiDefinition(
    id: 'appt_no_show',
    unit: KpiUnit.percent,
    higherIsBetter: false,
    businessTypes: _appointments,
    defaults: <String, KpiRange>{
      'salon': KpiRange(max: 5, source: KpiSource.us),
      'clinic': KpiRange(max: 7, source: KpiSource.us),
    },
  );

  static const KpiDefinition apptCancel = KpiDefinition(
    id: 'appt_cancel',
    unit: KpiUnit.percent,
    higherIsBetter: false,
    businessTypes: _appointments,
    defaults: <String, KpiRange>{
      'salon': KpiRange(max: 8, source: KpiSource.us),
      'clinic': KpiRange(max: 20, source: KpiSource.us),
    },
  );

  static const KpiDefinition staffUtilization = KpiDefinition(
    id: 'staff_utilization',
    unit: KpiUnit.percent,
    higherIsBetter: true,
    businessTypes: _appointments,
    defaults: <String, KpiRange>{
      'salon': KpiRange(min: 60, max: 85, source: KpiSource.us),
    },
  );

  static const KpiDefinition rebookRate = KpiDefinition(
    id: 'rebook_rate',
    unit: KpiUnit.percent,
    higherIsBetter: true,
    businessTypes: _appointments,
    defaults: <String, KpiRange>{
      'salon': KpiRange(min: 10, source: KpiSource.us),
    },
  );

  static const KpiDefinition onlineBooking = KpiDefinition(
    id: 'online_booking',
    unit: KpiUnit.percent,
    higherIsBetter: true,
    businessTypes: _appointments,
    defaults: <String, KpiRange>{
      'salon': KpiRange(min: 30, source: KpiSource.us),
    },
  );

  static const KpiDefinition wsAro = KpiDefinition(
    id: 'ws_aro',
    unit: KpiUnit.money,
    higherIsBetter: true,
    businessTypes: <String>{'auto_workshop'},
  );

  static const KpiDefinition wsElr = KpiDefinition(
    id: 'ws_elr',
    unit: KpiUnit.percent,
    higherIsBetter: true,
    businessTypes: <String>{'auto_workshop'},
    defaults: <String, KpiRange>{'auto_workshop': KpiRange(min: 90, source: KpiSource.us)},
  );

  static const KpiDefinition wsTechUtilization = KpiDefinition(
    id: 'ws_tech_utilization',
    unit: KpiUnit.percent,
    higherIsBetter: true,
    businessTypes: <String>{'auto_workshop'},
    defaults: <String, KpiRange>{'auto_workshop': KpiRange(min: 80, source: KpiSource.us)},
  );

  static const KpiDefinition wsHoursPerRo = KpiDefinition(
    id: 'ws_hours_per_ro',
    unit: KpiUnit.count,
    higherIsBetter: true,
    businessTypes: <String>{'auto_workshop'},
    defaults: <String, KpiRange>{'auto_workshop': KpiRange(min: 2, max: 3.5, source: KpiSource.us)},
  );

  static const KpiDefinition wsPartsLabor = KpiDefinition(
    id: 'ws_parts_labor',
    unit: KpiUnit.count,
    higherIsBetter: true,
    businessTypes: <String>{'auto_workshop'},
    defaults: <String, KpiRange>{'auto_workshop': KpiRange(min: 0.8, max: 1.2, source: KpiSource.us)},
  );

  static const KpiDefinition wsComeback = KpiDefinition(
    id: 'ws_comeback',
    unit: KpiUnit.percent,
    higherIsBetter: false,
    businessTypes: <String>{'auto_workshop'},
    defaults: <String, KpiRange>{'auto_workshop': KpiRange(max: 2, source: KpiSource.us)},
  );

  static const KpiDefinition hotelOccupancy = KpiDefinition(
    id: 'hotel_occupancy',
    unit: KpiUnit.percent,
    higherIsBetter: true,
    businessTypes: <String>{'hotel'},
    defaults: <String, KpiRange>{'hotel': KpiRange(min: 55, max: 80, source: KpiSource.us)},
  );

  static const KpiDefinition hotelAdr = KpiDefinition(
    id: 'hotel_adr',
    unit: KpiUnit.money,
    higherIsBetter: true,
    businessTypes: <String>{'hotel'},
  );

  static const KpiDefinition hotelRevpar = KpiDefinition(
    id: 'hotel_revpar',
    unit: KpiUnit.money,
    higherIsBetter: true,
    businessTypes: <String>{'hotel'},
  );

  static const KpiDefinition hotelGoppar = KpiDefinition(
    id: 'hotel_goppar',
    unit: KpiUnit.money,
    higherIsBetter: true,
    businessTypes: <String>{'hotel'},
    defaults: <String, KpiRange>{'hotel': KpiRange(min: 0, source: KpiSource.rule)},
  );

  static const Set<String> _online = <String>{
    'online_store', 'retail', 'fashion', 'electronics', 'supermarket', 'pharmacy',
    'bakery', 'restaurant', 'library', 'wholesale',
  };

  static const KpiDefinition onlineConversion = KpiDefinition(
    id: 'online_conversion',
    unit: KpiUnit.percent,
    higherIsBetter: true,
    businessTypes: _online,
    defaults: <String, KpiRange>{'*': KpiRange(min: 1.4, max: 4.9, source: KpiSource.us)},
  );

  static const KpiDefinition onlineAov = KpiDefinition(
    id: 'online_aov',
    unit: KpiUnit.money,
    higherIsBetter: true,
    businessTypes: _online,
  );

  static const KpiDefinition onlineShare = KpiDefinition(
    id: 'online_share',
    unit: KpiUnit.percent,
    higherIsBetter: true,
    businessTypes: _online,
  );

  static const KpiDefinition visitsPerMember = KpiDefinition(
    id: 'visits_per_member',
    unit: KpiUnit.count,
    higherIsBetter: true,
    businessTypes: <String>{'study_cafe'},
  );

  static const List<KpiDefinition> all = <KpiDefinition>[
    netMargin,
    breakEvenCover,
    salesGrowth,
    costOfGoods,
    primeCost,
    grossMargin,
    laborPct,
    rentPct,
    overheadPct,
    shrinkPct,
    inventoryTurnover,
    nearExpiry,
    onlineConversion,
    onlineAov,
    onlineShare,
    hotelOccupancy,
    hotelRevpar,
    hotelAdr,
    hotelGoppar,
    wsElr,
    wsTechUtilization,
    wsHoursPerRo,
    wsPartsLabor,
    wsComeback,
    wsAro,
    apptNoShow,
    apptCancel,
    staffUtilization,
    rebookRate,
    onlineBooking,
    memberChurn,
    earlyChurn,
    visitsPerMember,
    avgTicket,
    itemsPerSale,
    repeatRevenue,
  ];

  static List<KpiDefinition> forBusiness(String businessType) =>
      all.where((k) => k.appliesTo(businessType)).toList(growable: false);

  static KpiDefinition? byId(String id) {
    for (final k in all) {
      if (k.id == id) return k;
    }
    return null;
  }
}

/// مفتاح الإعداد اللي بيحفظ المدى اللي عدّله المحل لكل مؤشر.
const String kKpiRangesSetting = 'kpi_ranges_v1';

/// مدى كل مؤشر بعد تعديلات المحل (التعديل يغلب الافتراضي).
class KpiRanges {
  const KpiRanges(this.overrides);

  final Map<String, KpiRange> overrides;

  static const KpiRanges empty = KpiRanges(<String, KpiRange>{});

  KpiRange rangeFor(KpiDefinition kpi, String businessType) =>
      overrides[kpi.id] ?? kpi.defaultFor(businessType);

  bool isCustom(KpiDefinition kpi) => overrides.containsKey(kpi.id);

  KpiRanges withRange(String id, KpiRange? range) {
    final next = Map<String, KpiRange>.from(overrides);
    if (range == null) {
      next.remove(id);
    } else {
      next[id] = KpiRange(min: range.min, max: range.max);
    }
    return KpiRanges(next);
  }

  String encode() => jsonEncode(<String, Object?>{
        for (final e in overrides.entries) e.key: e.value.toJson(),
      });

  static KpiRanges decode(String raw) {
    if (raw.trim().isEmpty) return empty;
    try {
      final data = jsonDecode(raw);
      if (data is! Map) return empty;
      final out = <String, KpiRange>{};
      data.forEach((key, value) {
        final range = KpiRange.fromJson(value);
        if (key is String && range != null) out[key] = range;
      });
      return KpiRanges(out);
    } catch (_) {
      return empty;
    }
  }
}
