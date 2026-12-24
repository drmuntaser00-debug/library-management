import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/domain/verticals/job_titles.dart';
import 'package:library_management/models/user.dart';
import 'package:library_management/navigation/home_section.dart';

void main() {
  test('restaurant presets include cook, waiter, cashier and finance', () {
    final presets = jobTitlePresetsFor('restaurant');
    final ids = presets.map((p) => p.id).toSet();
    expect(ids.containsAll(<String>['manager', 'cook', 'waiter', 'cashier', 'finance']), isTrue);
    final cook = presets.firstWhere((p) => p.id == 'cook');
    expect(cook.role, UserRole.kitchen);
    expect(cook.landing, HomeSection.kitchen);
    final waiter = presets.firstWhere((p) => p.id == 'waiter');
    expect(waiter.landing, HomeSection.tables);
    final cashier = presets.firstWhere((p) => p.id == 'cashier');
    expect(cashier.role, UserRole.cashier);
    expect(cashier.landing, HomeSection.pos);
    final finance = presets.firstWhere((p) => p.id == 'finance');
    expect(finance.role, UserRole.accountant);
  });

  test('pharmacy, supermarket and gym presets match the business', () {
    final pharmacy = jobTitlePresetsFor('pharmacy').map((p) => p.id).toSet();
    expect(pharmacy.containsAll(<String>['pharmacist', 'cashier', 'stockkeeper']), isTrue);
    final supermarket = jobTitlePresetsFor('supermarket').map((p) => p.id).toSet();
    expect(supermarket.containsAll(<String>['cashier', 'stockkeeper', 'finance']), isTrue);
    final gym = jobTitlePresetsFor('gym');
    expect(gym.map((p) => p.id).toSet().containsAll(<String>['receptionist', 'coach']), isTrue);
    final coach = gym.firstWhere((p) => p.id == 'coach');
    expect(coach.role, UserRole.coach);
    final receptionist = gym.firstWhere((p) => p.id == 'receptionist');
    expect(receptionist.role, UserRole.receptionist);
    expect(receptionist.landing, HomeSection.clients);
  });

  test('unknown business falls back to library presets', () {
    final presets = jobTitlePresetsFor('unknown-type');
    expect(presets, isNotEmpty);
    expect(presets.first.id, 'manager');
    expect(jobTitlePresetsFor(null).isNotEmpty, isTrue);
  });

  test('every preset has titles, permissions and a landing screen', () {
    for (final business in <String>['restaurant', 'pharmacy', 'supermarket', 'gym', 'library', 'retail']) {
      for (final preset in jobTitlePresetsFor(business)) {
        expect(preset.titleAr.trim(), isNotEmpty);
        expect(preset.titleEn.trim(), isNotEmpty);
        expect(preset.permissionsAr.trim(), isNotEmpty);
        expect(preset.permissionsEn.trim(), isNotEmpty);
      }
    }
  });

  test('findJobTitlePreset matches arabic, english and id', () {
    expect(findJobTitlePreset('restaurant', 'شيف / طباخ')?.id, 'cook');
    expect(findJobTitlePreset('restaurant', 'cashier')?.id, 'cashier');
    expect(findJobTitlePreset('restaurant', 'cook')?.role, UserRole.kitchen);
    expect(findJobTitlePreset('restaurant', ''), isNull);
    expect(findJobTitlePreset('restaurant', 'غير موجود'), isNull);
  });
}
