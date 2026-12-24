import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/services/licensing/license_plans.dart';

void main() {
  test('tier feature flags and limits', () {
    expect(LicensePlans.basic.has(LicenseFeature.kitchen), isFalse);
    expect(LicensePlans.pro.has(LicenseFeature.kitchen), isTrue);
    expect(LicensePlans.pro.has(LicenseFeature.hub), isTrue);
    expect(LicensePlans.pro.has(LicenseFeature.multiBranch), isFalse);
    expect(LicensePlans.enterprise.has(LicenseFeature.multiBranch), isTrue);
    expect(LicensePlans.basic.limits.maxUsers, 3);
    expect(PlanLimits.isUnlimited(LicensePlans.enterprise.limits.maxUsers), isTrue);
    expect(PlanLimits.isUnlimited(LicensePlans.pro.limits.maxProducts), isFalse);
  });

  test('generated activation codes verify and bind to tier and expiry', () {
    final now = DateTime(2026, 12, 24);
    final expiry = DateTime(2027, 12, 31);
    final code = LicenseCodes.generate(LicenseTier.pro, expiry);
    expect(code.startsWith('LM-P-20271231-'), isTrue);
    final parsed = LicenseCodes.parse(code, now: now);
    expect(parsed.valid, isTrue);
    expect(parsed.tier, LicenseTier.pro);
    expect(parsed.expiresAt, expiry);

    final enterprise = LicenseCodes.generate(LicenseTier.enterprise, expiry);
    expect(LicenseCodes.parse(enterprise.toLowerCase(), now: now).tier, LicenseTier.enterprise);

    final badTier = code.replaceFirst('LM-P-', 'LM-E-');
    expect(LicenseCodes.parse(badTier, now: now).valid, isFalse);
    expect(LicenseCodes.parse('${code}X', now: now).valid, isFalse);
    expect(LicenseCodes.parse('LM-P-20271231-00000000', now: now).valid, isFalse);
    expect(LicenseCodes.parse('garbage', now: now).valid, isFalse);
  });

  test('expired activation code is rejected', () {
    final code = LicenseCodes.generate(LicenseTier.pro, DateTime(2026, 1, 1));
    final parsed = LicenseCodes.parse(code, now: DateTime(2026, 12, 24));
    expect(parsed.valid, isFalse);
    expect(parsed.error, 'EXPIRED_CODE');
    expect(LicenseCodes.parse(code, now: DateTime(2025, 12, 31)).valid, isTrue);
  });

  test('trial gives Pro for 14 days then falls back to Basic', () {
    final first = DateTime(2026, 12, 1, 10);
    final day1 = LicenseEvaluator.evaluate(code: '', firstRunAt: first, now: DateTime(2026, 12, 2));
    expect(day1.tier, LicenseTier.pro);
    expect(day1.isTrial, isTrue);
    expect(day1.hasFeature(LicenseFeature.kitchen), isTrue);
    expect(day1.daysLeft, 13);

    final lastDay = LicenseEvaluator.evaluate(code: '', firstRunAt: first, now: DateTime(2026, 12, 14));
    expect(lastDay.isTrial, isTrue);

    final after = LicenseEvaluator.evaluate(code: '', firstRunAt: first, now: DateTime(2026, 12, 15));
    expect(after.tier, LicenseTier.basic);
    expect(after.isTrial, isFalse);
    expect(after.hasFeature(LicenseFeature.kitchen), isFalse);
    expect(after.isBasicFallback, isTrue);
  });

  test('activated code overrides trial and expiry', () {
    final now = DateTime(2026, 12, 24);
    final code = LicenseCodes.generate(LicenseTier.enterprise, DateTime(2028, 1, 1));
    final state = LicenseEvaluator.evaluate(
      code: code,
      firstRunAt: DateTime(2020, 1, 1),
      now: now,
    );
    expect(state.tier, LicenseTier.enterprise);
    expect(state.activated, isTrue);
    expect(state.hasFeature(LicenseFeature.multiBranch), isTrue);
    expect(state.daysLeft, isNotNull);

    final invalid = LicenseEvaluator.evaluate(
      code: 'LM-P-20271231-BAD00000',
      firstRunAt: DateTime(2020, 1, 1),
      now: now,
    );
    expect(invalid.tier, LicenseTier.basic);
  });
}
