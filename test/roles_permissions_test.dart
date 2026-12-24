import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/domain/verticals/app_module.dart';
import 'package:library_management/domain/verticals/business_template.dart';
import 'package:library_management/domain/verticals/role_templates.dart';
import 'package:library_management/models/user.dart';
import 'package:library_management/navigation/home_section.dart';
import 'package:library_management/services/security/permissions.dart';

User _user(UserRole role, {bool active = true}) => User(
      id: 1,
      username: 'u',
      passwordHash: 'h',
      passwordSalt: 's',
      role: role,
      isActive: active,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

void main() {
  group('kitchen role', () {
    test('sees only the kitchen display and no prices', () {
      final sections = visibleSectionsFor(
        _user(UserRole.kitchen),
        BusinessTemplate.restaurant,
      );
      expect(sections, <HomeSection>[HomeSection.kitchen]);
      expect(can(_user(UserRole.kitchen), AppPermission.viewPrices), isFalse);
      expect(can(_user(UserRole.kitchen), AppPermission.manageSales), isFalse);
    });
  });

  group('cashier role', () {
    test('has POS and sales history only, never settings or reports', () {
      final sections = visibleSectionsFor(
        _user(UserRole.cashier),
        BusinessTemplate.supermarket,
      );
      expect(sections.contains(HomeSection.pos), isTrue);
      expect(sections.contains(HomeSection.sales), isTrue);
      expect(sections.contains(HomeSection.settings), isFalse);
      expect(sections.contains(HomeSection.reports), isFalse);
      expect(sections.contains(HomeSection.users), isFalse);
      expect(landingSectionFor(_user(UserRole.cashier), sections), HomeSection.pos);
    });
  });

  group('waiter role', () {
    test('lands on tables and sees only tables/orders work', () {
      final sections = visibleSectionsFor(_user(UserRole.waiter), BusinessTemplate.restaurant);
      expect(sections, <HomeSection>[HomeSection.tables]);
      expect(sections.contains(HomeSection.kitchen), isFalse);
      expect(sections.contains(HomeSection.pos), isFalse);
      expect(can(_user(UserRole.waiter), AppPermission.viewPrices), isTrue);
      expect(landingSectionFor(_user(UserRole.waiter), sections), HomeSection.tables);
    });
  });

  group('pharmacy and stock keeper', () {
    test('pharmacist sells and manages stock but cannot reach reports', () {
      final sections = visibleSectionsFor(_user(UserRole.pharmacist), BusinessTemplate.pharmacy);
      expect(sections.contains(HomeSection.pos), isTrue);
      expect(sections.contains(HomeSection.products), isTrue);
      expect(sections.contains(HomeSection.inventory), isTrue);
      expect(sections.contains(HomeSection.reports), isFalse);
    });

    test('stock keeper handles purchases and products, not selling', () {
      final sections = visibleSectionsFor(_user(UserRole.stockkeeper), BusinessTemplate.pharmacy);
      expect(sections.contains(HomeSection.purchases), isTrue);
      expect(sections.contains(HomeSection.products), isTrue);
      expect(sections.contains(HomeSection.pos), isFalse);
    });
  });

  group('gym vertical', () {
    test('template exists, keyed in settings, and has no kitchen', () {
      expect(BusinessTemplate.gym.id, 'gym');
      expect(BusinessTemplate.all.any((t) => t.id == 'gym'), isTrue);
      final modules = modulesForTemplate(BusinessTemplate.gym);
      expect(modules[AppModule.kitchen], isFalse);
      expect(modules[AppModule.clients], isTrue);
    });

    test('receptionist lands on members and coach sees the dashboard only', () {
      final reception = visibleSectionsFor(_user(UserRole.receptionist), BusinessTemplate.gym);
      expect(reception.contains(HomeSection.clients), isTrue);
      expect(landingSectionFor(_user(UserRole.receptionist), reception), HomeSection.clients);

      final coach = visibleSectionsFor(_user(UserRole.coach), BusinessTemplate.gym);
      expect(coach, <HomeSection>[HomeSection.dashboard]);
    });

    test('role list offered per vertical matches the business', () {
      expect(rolesForTemplate(BusinessTemplate.restaurant), contains(UserRole.kitchen));
      expect(rolesForTemplate(BusinessTemplate.pharmacy), contains(UserRole.pharmacist));
      expect(rolesForTemplate(BusinessTemplate.supermarket), contains(UserRole.stockkeeper));
      expect(rolesForTemplate(BusinessTemplate.gym), contains(UserRole.receptionist));
      expect(rolesForTemplate(BusinessTemplate.library), contains(UserRole.employee));
    });
  });

  group('admin and inactive users', () {
    test('admin sees everything except user management throughout the business', () {
      final sections = visibleSectionsFor(_user(UserRole.admin), BusinessTemplate.restaurant);
      expect(sections.contains(HomeSection.users), isFalse);
      expect(sections.contains(HomeSection.reports), isTrue);
      expect(sections.contains(HomeSection.kitchen), isTrue);
      expect(landingSectionFor(_user(UserRole.admin), sections), HomeSection.dashboard);
    });

    test('inactive users get no sections', () {
      expect(visibleSectionsFor(_user(UserRole.admin, active: false), BusinessTemplate.library), isEmpty);
      expect(can(null, AppPermission.viewDashboard), isFalse);
    });
  });
}
