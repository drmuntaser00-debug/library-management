/// مستويات الاشتراك. الاشتراك نفسه شهادة موقّعة من السيرفر (license_token.dart).
enum LicenseTier { basic, pro, enterprise }

/// المزايا المقفولة حسب الباقة.
enum LicenseFeature {
  kitchen,
  purchases,
  loyalty,
  audit,
  accounting,
  publicBackup,
  hub,
  reports,
  multiBranch,
}

/// حدود كل باقة: القيمة السالبة تعني غير محدود.
class PlanLimits {
  const PlanLimits({
    required this.maxUsers,
    required this.maxBranches,
    required this.maxProducts,
  });

  final int maxUsers;
  final int maxBranches;
  final int maxProducts;

  static bool isUnlimited(int value) => value < 0;
}

/// تعريف باقة واحدة: المستوى والمزايا والحدود.
class LicensePlan {
  const LicensePlan({
    required this.tier,
    required this.features,
    required this.limits,
  });

  final LicenseTier tier;
  final Set<LicenseFeature> features;
  final PlanLimits limits;

  bool has(LicenseFeature feature) => features.contains(feature);
}

/// خطط الترخيص الثلاث ومدة التجربة المجانية.
class LicensePlans {
  LicensePlans._();

  static const int trialDays = 14;

  static const Set<LicenseFeature> _basicFeatures = <LicenseFeature>{};

  static const Set<LicenseFeature> _proFeatures = <LicenseFeature>{
    LicenseFeature.kitchen,
    LicenseFeature.purchases,
    LicenseFeature.loyalty,
    LicenseFeature.audit,
    LicenseFeature.accounting,
    LicenseFeature.publicBackup,
    LicenseFeature.hub,
    LicenseFeature.reports,
  };

  static const Set<LicenseFeature> _enterpriseFeatures = <LicenseFeature>{
    LicenseFeature.kitchen,
    LicenseFeature.purchases,
    LicenseFeature.loyalty,
    LicenseFeature.audit,
    LicenseFeature.accounting,
    LicenseFeature.publicBackup,
    LicenseFeature.hub,
    LicenseFeature.reports,
    LicenseFeature.multiBranch,
  };

  static const LicensePlan basic = LicensePlan(
    tier: LicenseTier.basic,
    features: _basicFeatures,
    limits: PlanLimits(maxUsers: 3, maxBranches: 1, maxProducts: 300),
  );

  static const LicensePlan pro = LicensePlan(
    tier: LicenseTier.pro,
    features: _proFeatures,
    limits: PlanLimits(maxUsers: 10, maxBranches: 3, maxProducts: 5000),
  );

  static const LicensePlan enterprise = LicensePlan(
    tier: LicenseTier.enterprise,
    features: _enterpriseFeatures,
    limits: PlanLimits(maxUsers: -1, maxBranches: -1, maxProducts: -1),
  );

  static LicensePlan forTier(LicenseTier tier) {
    switch (tier) {
      case LicenseTier.basic:
        return basic;
      case LicenseTier.pro:
        return pro;
      case LicenseTier.enterprise:
        return enterprise;
    }
  }
}

/// حالة الترخيص المحسوبة الآن: الخطة، هل هي تجربة، وتاريخ الانتهاء.
class LicenseState {
  const LicenseState({
    required this.tier,
    required this.plan,
    required this.isTrial,
    required this.activated,
    this.expiresAt,
    required this.now,
  });

  final LicenseTier tier;
  final LicensePlan plan;
  final bool isTrial;
  final bool activated;
  final DateTime? expiresAt;
  final DateTime now;

  bool hasFeature(LicenseFeature feature) => plan.has(feature);

  bool get isBasicFallback => tier == LicenseTier.basic && !isTrial && !activated;

  /// الأيام المتبقية حتى الانتهاء (أو null لو بدون تاريخ).
  int? get daysLeft {
    final end = expiresAt;
    if (end == null) return null;
    final today = DateTime(now.year, now.month, now.day);
    final last = DateTime(end.year, end.month, end.day);
    final diff = last.difference(today).inDays;
    return diff < 0 ? 0 : diff;
  }
}
