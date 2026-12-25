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
}
