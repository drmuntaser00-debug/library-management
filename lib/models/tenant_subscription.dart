import '../utils/type_parsers.dart';

/// اشتراك النشاط نفسه في المنصة (الترخيص/الباقة) — غير اشتراكات عملاء المكتبة.
class TenantSubscription {
  const TenantSubscription({
    this.id,
    required this.planCode,
    required this.planName,
    this.price = 0,
    required this.startsAt,
    this.expiresAt,
    this.maxUsers = -1,
    this.maxBranches = -1,
    this.maxProducts = -1,
    this.maxSubscribers = -1,
    this.status = 'active',
    this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  final int? id;
  final String planCode;
  final String planName;
  final double price;
  final DateTime startsAt;

  /// null تعني ترخيصاً محلياً بلا تاريخ انتهاء (Free / Local).
  final DateTime? expiresAt;
  final int maxUsers;
  final int maxBranches;
  final int maxProducts;
  final int maxSubscribers;
  final String status;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isLifetime => expiresAt == null;
  bool get isCancelled => status == 'cancelled';

  factory TenantSubscription.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return TenantSubscription(
      id: parseIntOrNull(map['id']),
      planCode: (map['plan_code'] as String?) ?? 'local',
      planName: (map['plan_name'] as String?) ?? 'Local',
      price: parseDouble(map['price']),
      startsAt: parseDate(map['starts_at']) ?? createdAt,
      expiresAt: parseDate(map['expires_at']),
      maxUsers: parseInteger(map['max_users'], fallback: -1),
      maxBranches: parseInteger(map['max_branches'], fallback: -1),
      maxProducts: parseInteger(map['max_products'], fallback: -1),
      maxSubscribers: parseInteger(map['max_subscribers'], fallback: -1),
      status: (map['status'] as String?) ?? 'active',
      notes: map['notes'] as String?,
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        if (id != null) 'id': id,
        'plan_code': planCode,
        'plan_name': planName,
        'price': price,
        'starts_at': startsAt.toIso8601String(),
        'expires_at': isoOrNull(expiresAt),
        'max_users': maxUsers,
        'max_branches': maxBranches,
        'max_products': maxProducts,
        'max_subscribers': maxSubscribers,
        'status': status,
        'notes': notes,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };
}

/// باقة من كتالوج باقات المنصة (تُستخدم لعرض الخطط وتفعيلها).
class TenantPlanOption {
  const TenantPlanOption({
    required this.code,
    required this.nameAr,
    required this.nameEn,
    required this.monthlyPrice,
    required this.yearlyPrice,
    required this.durationDays,
    required this.maxUsers,
    required this.maxBranches,
    required this.maxProducts,
    required this.maxSubscribers,
    required this.descriptionAr,
    required this.descriptionEn,
    this.isLifetime = false,
  });

  final String code;
  final String nameAr;
  final String nameEn;
  final double monthlyPrice;
  final double yearlyPrice;
  final int durationDays;
  final int maxUsers;
  final int maxBranches;
  final int maxProducts;
  final int maxSubscribers;
  final String descriptionAr;
  final String descriptionEn;
  final bool isLifetime;

  static const TenantPlanOption local = TenantPlanOption(
    code: 'local',
    nameAr: 'محلي مجاني',
    nameEn: 'Free / Local',
    monthlyPrice: 0,
    yearlyPrice: 0,
    durationDays: 0,
    maxUsers: 1,
    maxBranches: 1,
    maxProducts: -1,
    maxSubscribers: -1,
    descriptionAr: 'محل واحد وجهاز واحد: نقاط بيع ومخزون ومنيو محلي ونسخ احتياطي محلي.',
    descriptionEn: 'One shop, one device: POS, inventory, local menu and local backups.',
    isLifetime: true,
  );

  static const TenantPlanOption starter = TenantPlanOption(
    code: 'starter',
    nameAr: 'Starter',
    nameEn: 'Starter',
    monthlyPrice: 400,
    yearlyPrice: 3800,
    durationDays: 365,
    maxUsers: 3,
    maxBranches: 1,
    maxProducts: -1,
    maxSubscribers: -1,
    descriptionAr: 'محل واحد: كل المزايا + طاولات غير محدودة + تقارير متقدمة + طباعة.',
    descriptionEn: 'One shop: all features, unlimited tables, advanced reports and printing.',
  );

  static const TenantPlanOption pro = TenantPlanOption(
    code: 'pro',
    nameAr: 'Pro',
    nameEn: 'Pro',
    monthlyPrice: 850,
    yearlyPrice: 8000,
    durationDays: 365,
    maxUsers: 10,
    maxBranches: 2,
    maxProducts: -1,
    maxSubscribers: -1,
    descriptionAr: 'فرع أو فرعان: مزامنة سحابية، نسخ احتياطي تلقائي، عدة مستخدمين وصلاحيات.',
    descriptionEn: 'One or two branches: cloud sync, automatic backups, several users and permissions.',
  );

  static const TenantPlanOption business = TenantPlanOption(
    code: 'business',
    nameAr: 'Business',
    nameEn: 'Business',
    monthlyPrice: 2000,
    yearlyPrice: 19000,
    durationDays: 365,
    maxUsers: -1,
    maxBranches: 10,
    maxProducts: -1,
    maxSubscribers: -1,
    descriptionAr: 'عدة فروع وتقارير مقارنة فروع ودعم أولوية.',
    descriptionEn: 'Multiple branches, branch comparison reports and priority support.',
  );

  static const List<TenantPlanOption> catalog = <TenantPlanOption>[
    starter,
    pro,
    business,
  ];

  static TenantPlanOption? byCode(String code) {
    if (code == local.code) return local;
    for (final plan in catalog) {
      if (plan.code == code) return plan;
    }
    return null;
  }

  String name(String languageCode) => languageCode == 'en' ? nameEn : nameAr;
  String description(String languageCode) => languageCode == 'en' ? descriptionEn : descriptionAr;
}
