import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/domain/verticals/business_template.dart';
import 'package:library_management/models/user.dart';
import 'package:library_management/navigation/home_section.dart';
import 'package:library_management/services/security/permissions.dart';

User _user(UserRole role, {String? jobTitle}) => User(
      id: 1,
      username: 'u',
      passwordHash: 'h',
      passwordSalt: 's',
      role: role,
      jobTitle: jobTitle,
      isActive: true,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

void main() {
  test('job title decides the landing section when allowed', () {
    final cook = _user(UserRole.kitchen, jobTitle: 'cook');
    final sections = visibleSectionsFor(cook, BusinessTemplate.restaurant);
    expect(sections, <HomeSection>[HomeSection.kitchen]);
    expect(
      landingSectionFor(cook, sections, businessId: 'restaurant'),
      HomeSection.kitchen,
    );

    final cashier = _user(UserRole.cashier, jobTitle: 'cashier');
    final cashierSections = visibleSectionsFor(cashier, BusinessTemplate.restaurant);
    expect(
      landingSectionFor(cashier, cashierSections, businessId: 'restaurant'),
      HomeSection.pos,
    );

    final waiter = _user(UserRole.waiter, jobTitle: 'waiter');
    expect(jobTitleLandingFor('restaurant', 'waiter'), HomeSection.tables);
    expect(
      landingSectionFor(waiter, visibleSectionsFor(waiter, BusinessTemplate.restaurant), businessId: 'restaurant'),
      HomeSection.tables,
    );
  });

  test('unknown or missing job title falls back to the role default', () {
    final cashier = _user(UserRole.cashier);
    final sections = visibleSectionsFor(cashier, BusinessTemplate.supermarket);
    expect(landingSectionFor(cashier, sections, businessId: 'supermarket'), HomeSection.pos);
    expect(landingSectionFor(_user(UserRole.cashier, jobTitle: 'nope'), sections, businessId: 'supermarket'), HomeSection.pos);
    expect(jobTitleLandingFor('restaurant', ''), isNull);
  });

  test('job title landing is ignored when section is not permitted', () {
    final admin = _user(UserRole.admin, jobTitle: 'stockkeeper');
    final sections = visibleSectionsFor(admin, BusinessTemplate.pharmacy);
    expect(landingSectionFor(admin, sections, businessId: 'pharmacy'), HomeSection.inventory);
    expect(landingSectionFor(admin, <HomeSection>[HomeSection.dashboard], businessId: 'pharmacy'), HomeSection.dashboard);
  });
}
