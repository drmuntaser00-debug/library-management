import 'dart:convert';

import 'package:crypto/crypto.dart';

/// باقات الترخيص المحلي (تعمل أوفلاين بالكامل).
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

  /// سر التوقيع المحلي لكود التفعيل (تحقق أوفلاين).
  static const String secret = 'pally-library-license-v1-2026';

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

/// نتيجة فحص كود التفعيل.
class LicenseCodeResult {
  const LicenseCodeResult({
    required this.valid,
    this.error,
    this.tier,
    this.expiresAt,
  });

  final bool valid;
  final String? error;
  final LicenseTier? tier;
  final DateTime? expiresAt;
}

/// توليد وفحص أكواد التفعيل الموقعة محلياً:
/// الصيغة: LM-<B|P|E>-<YYYYMMDD>-<8 أحرف من SHA-256>.
class LicenseCodes {
  LicenseCodes._();

  static String tierCode(LicenseTier tier) {
    switch (tier) {
      case LicenseTier.basic:
        return 'B';
      case LicenseTier.pro:
        return 'P';
      case LicenseTier.enterprise:
        return 'E';
    }
  }

  static LicenseTier? tierFromCode(String code) {
    switch (code.trim().toUpperCase()) {
      case 'B':
        return LicenseTier.basic;
      case 'P':
        return LicenseTier.pro;
      case 'E':
        return LicenseTier.enterprise;
    }
    return null;
  }

  static String dateCode(DateTime date) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${date.year.toString().padLeft(4, '0')}${two(date.month)}${two(date.day)}';
  }

  static String checksum(LicenseTier tier, String expiryDateCode) {
    final payload = '${LicensePlans.secret}|${tierCode(tier)}|$expiryDateCode';
    final digest = sha256.convert(utf8.encode(payload)).toString().toUpperCase();
    return digest.substring(0, 8);
  }

  /// إنشاء كود تفعيل لباقة وتاريخ انتهاء معيّنين.
  static String generate(LicenseTier tier, DateTime expiresAt) {
    final date = dateCode(expiresAt);
    return 'LM-${tierCode(tier)}-$date-${checksum(tier, date)}';
  }

  /// فحص كود التفعيل محلياً بدون إنترنت.
  static LicenseCodeResult parse(String raw, {DateTime? now}) {
    final at = now ?? DateTime.now();
    final code = raw.trim().toUpperCase();
    final parts = code.split('-');
    if (parts.length != 4 || parts[0] != 'LM') {
      return const LicenseCodeResult(valid: false, error: 'INVALID_CODE');
    }
    final tier = tierFromCode(parts[1]);
    if (tier == null) {
      return const LicenseCodeResult(valid: false, error: 'INVALID_CODE');
    }
    final dateCodeText = parts[2];
    if (dateCodeText.length != 8) {
      return const LicenseCodeResult(valid: false, error: 'INVALID_CODE');
    }
    final year = int.tryParse(dateCodeText.substring(0, 4));
    final month = int.tryParse(dateCodeText.substring(4, 6));
    final day = int.tryParse(dateCodeText.substring(6, 8));
    if (year == null || month == null || day == null || month < 1 || month > 12 || day < 1 || day > 31) {
      return const LicenseCodeResult(valid: false, error: 'INVALID_CODE');
    }
    final expected = checksum(tier, dateCodeText);
    if (expected != parts[3]) {
      return const LicenseCodeResult(valid: false, error: 'INVALID_CODE');
    }
    final expiry = DateTime(year, month, day);
    final today = DateTime(at.year, at.month, at.day);
    if (expiry.isBefore(today)) {
      return LicenseCodeResult(
        valid: false,
        error: 'EXPIRED_CODE',
        tier: tier,
        expiresAt: expiry,
      );
    }
    return LicenseCodeResult(
      valid: true,
      tier: tier,
      expiresAt: expiry,
    );
  }
}

/// تقييم حالة الترخيص: كود مفعّل، أو تجربة مجانية، أو أساسي.
class LicenseEvaluator {
  LicenseEvaluator._();

  static LicenseState evaluate({
    required String code,
    DateTime? firstRunAt,
    required DateTime now,
    int trialDays = LicensePlans.trialDays,
  }) {
    if (code.trim().isNotEmpty) {
      final result = LicenseCodes.parse(code, now: now);
      if (result.valid && result.tier != null) {
        final plan = LicensePlans.forTier(result.tier!);
        return LicenseState(
          tier: result.tier!,
          plan: plan,
          isTrial: false,
          activated: true,
          expiresAt: result.expiresAt,
          now: now,
        );
      }
    }
    final start = firstRunAt ?? now;
    final trialEnd = DateTime(start.year, start.month, start.day).add(Duration(days: trialDays));
    final today = DateTime(now.year, now.month, now.day);
    if (today.isBefore(trialEnd)) {
      return LicenseState(
        tier: LicenseTier.pro,
        plan: LicensePlans.pro,
        isTrial: true,
        activated: false,
        expiresAt: trialEnd,
        now: now,
      );
    }
    return LicenseState(
      tier: LicenseTier.basic,
      plan: LicensePlans.basic,
      isTrial: false,
      activated: false,
      expiresAt: null,
      now: now,
    );
  }
}
