import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/domain/verticals/business_template.dart';
import 'package:library_management/models/user.dart';
import 'package:library_management/navigation/app_nav.dart';
import 'package:library_management/navigation/home_section.dart';
import 'package:library_management/services/security/permissions.dart';

User _user(UserRole role, {bool active = true, String? jobTitle}) => User(
      id: 1,
      username: 'u',
      passwordHash: 'h',
      passwordSalt: 's',
      role: role,
      jobTitle: jobTitle,
      isActive: active,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

List<String> _navIds(User user, BusinessTemplate template) {
  final sections = visibleSectionsFor(user, template);
  final groups = visibleAppNavGroups(user, sections, template);
  return <String>[
    for (final group in groups)
      for (final entry in group.entries) entry.id,
  ];
}

void main() {
  group('role home screens are focused', () {
    test('cashier gets POS, shift summary and sales only', () {
      final user = _user(UserRole.cashier);
      final sections = visibleSectionsFor(user, BusinessTemplate.restaurant);
      expect(sections, <HomeSection>[HomeSection.pos, HomeSection.sales]);
      expect(landingSectionFor(user, sections), HomeSection.pos);
      final ids = _navIds(user, BusinessTemplate.restaurant);
      expect(ids.contains('pos'), isTrue);
      expect(ids.contains('sales'), isTrue);
      expect(ids.contains('daily_summary'), isTrue);
      expect(ids.contains('orders'), isFalse);
      expect(ids.contains('kitchen'), isFalse);
      expect(ids.contains('settings'), isFalse);
    });

    test('waiter gets tables and orders only', () {
      final user = _user(UserRole.waiter);
      final sections = visibleSectionsFor(user, BusinessTemplate.restaurant);
      expect(sections, <HomeSection>[HomeSection.tables]);
      expect(landingSectionFor(user, sections), HomeSection.tables);
      final ids = _navIds(user, BusinessTemplate.restaurant);
      expect(ids, containsAll(<String>['tables', 'orders', 'waiter']));
      expect(ids.contains('pos'), isFalse);
      expect(ids.contains('kitchen'), isFalse);
      expect(ids.contains('reports'), isFalse);
    });

    test('cook gets the kitchen display only', () {
      final user = _user(UserRole.kitchen, jobTitle: 'cook');
      final sections = visibleSectionsFor(user, BusinessTemplate.restaurant);
      expect(sections, <HomeSection>[HomeSection.kitchen]);
      expect(landingSectionFor(user, sections, businessId: 'restaurant'), HomeSection.kitchen);
      expect(_navIds(user, BusinessTemplate.restaurant), <String>['kitchen']);
    });

    test('accountant gets finance screens only', () {
      final user = _user(UserRole.accountant);
      final sections = visibleSectionsFor(user, BusinessTemplate.pharmacy);
      expect(sections, <HomeSection>[HomeSection.debts, HomeSection.reports]);
      expect(landingSectionFor(user, sections), HomeSection.reports);
      final ids = _navIds(user, BusinessTemplate.pharmacy);
      expect(ids, containsAll(<String>['accounting', 'reports', 'debts']));
      expect(ids.contains('pos'), isFalse);
      expect(ids.contains('settings'), isFalse);
    });

    test('stock keeper gets products, inventory and purchases only', () {
      final user = _user(UserRole.stockkeeper, jobTitle: 'stockkeeper');
      final sections = visibleSectionsFor(user, BusinessTemplate.pharmacy);
      expect(
        sections.toSet(),
        <HomeSection>{
          HomeSection.products,
          HomeSection.inventory,
          HomeSection.purchases,
        },
      );
      expect(landingSectionFor(user, sections, businessId: 'pharmacy'), HomeSection.inventory);
    });

    test('pharmacist gets sales, products and stock only', () {
      final user = _user(UserRole.pharmacist, jobTitle: 'pharmacist');
      final sections = visibleSectionsFor(user, BusinessTemplate.pharmacy);
      expect(
        sections.toSet(),
        <HomeSection>{
          HomeSection.pos,
          HomeSection.products,
          HomeSection.inventory,
        },
      );
      expect(landingSectionFor(user, sections, businessId: 'pharmacy'), HomeSection.pos);
    });

    test('receptionist gets members, sales and debts only', () {
      final user = _user(UserRole.receptionist);
      final sections = visibleSectionsFor(user, BusinessTemplate.gym);
      expect(
        sections.toSet(),
        <HomeSection>{
          HomeSection.clients,
          HomeSection.pos,
          HomeSection.sales,
          HomeSection.debts,
        },
      );
      expect(landingSectionFor(user, sections), HomeSection.clients);
    });

    test('coach sees the dashboard only and library staff get sales work', () {
      expect(
        visibleSectionsFor(_user(UserRole.coach), BusinessTemplate.gym),
        <HomeSection>[HomeSection.dashboard],
      );
      final staff = visibleSectionsFor(_user(UserRole.employee), BusinessTemplate.library);
      expect(staff.contains(HomeSection.pos), isTrue);
      expect(staff.contains(HomeSection.clients), isTrue);
      expect(staff.contains(HomeSection.products), isTrue);
      expect(staff.contains(HomeSection.settings), isFalse);
      expect(staff.contains(HomeSection.reports), isFalse);
    });
  });

  group('general manager sees everything', () {
    test('admin sees all business sections except user management', () {
      final admin = _user(UserRole.admin);
      final sections = visibleSectionsFor(admin, BusinessTemplate.restaurant);
      expect(sections.contains(HomeSection.dashboard), isTrue);
      expect(sections.contains(HomeSection.pos), isTrue);
      expect(sections.contains(HomeSection.kitchen), isTrue);
      expect(sections.contains(HomeSection.tables), isTrue);
      expect(sections.contains(HomeSection.reports), isTrue);
      expect(sections.contains(HomeSection.settings), isTrue);
      expect(sections.contains(HomeSection.backup), isTrue);
      expect(sections.contains(HomeSection.branches), isTrue);
      expect(sections.contains(HomeSection.users), isFalse);
      expect(landingSectionFor(admin, sections), HomeSection.dashboard);
    });

    test('super admin sees every section turned on for the business', () {
      final sections = visibleSectionsFor(_user(UserRole.superAdmin), BusinessTemplate.restaurant);
      expect(sections.contains(HomeSection.users), isTrue);
      expect(sections.contains(HomeSection.branches), isTrue);
      expect(sections.contains(HomeSection.settings), isTrue);
      expect(sections.contains(HomeSection.subscription), isTrue);
    });
  });

  group('server account only system settings', () {
    const systemSections = <HomeSection>[
      HomeSection.settings,
      HomeSection.data,
      HomeSection.backup,
      HomeSection.tools,
      HomeSection.users,
      HomeSection.branches,
      HomeSection.subscription,
      HomeSection.audit,
    ];

    test('only admin and super admin count as the server account', () {
      expect(isServerAccount(_user(UserRole.admin)), isTrue);
      expect(isServerAccount(_user(UserRole.superAdmin)), isTrue);
      for (final role in <UserRole>[
        UserRole.branch_manager,
        UserRole.employee,
        UserRole.cashier,
        UserRole.kitchen,
        UserRole.waiter,
        UserRole.pharmacist,
        UserRole.stockkeeper,
        UserRole.receptionist,
        UserRole.coach,
        UserRole.accountant,
      ]) {
        expect(isServerAccount(_user(role)), isFalse, reason: role.name);
      }
      expect(isServerAccount(_user(UserRole.admin, active: false)), isFalse);
    });

    test('employee accounts never see or open system settings', () {
      for (final role in <UserRole>[
        UserRole.branch_manager,
        UserRole.employee,
        UserRole.cashier,
        UserRole.kitchen,
        UserRole.waiter,
        UserRole.pharmacist,
        UserRole.stockkeeper,
        UserRole.receptionist,
        UserRole.coach,
        UserRole.accountant,
      ]) {
        final user = _user(role);
        final sections = visibleSectionsFor(user, BusinessTemplate.pharmacy);
        for (final section in systemSections) {
          expect(sections.contains(section), isFalse, reason: '${role.name}:$section');
          expect(
            canAccessSection(user, section, BusinessTemplate.pharmacy),
            isFalse,
            reason: '${role.name}:$section',
          );
        }
      }
    });

    test('admin can open settings but not user management without permission', () {
      final admin = _user(UserRole.admin);
      expect(canAccessSection(admin, HomeSection.settings, BusinessTemplate.restaurant), isTrue);
      expect(canAccessSection(admin, HomeSection.backup, BusinessTemplate.restaurant), isTrue);
      expect(canAccessSection(admin, HomeSection.users, BusinessTemplate.restaurant), isFalse);
      expect(
        canAccessSection(_user(UserRole.superAdmin), HomeSection.users, BusinessTemplate.restaurant),
        isTrue,
      );
    });

    test('branch manager works without system settings', () {
      final manager = _user(UserRole.branch_manager);
      final sections = visibleSectionsFor(manager, BusinessTemplate.restaurant);
      expect(sections.contains(HomeSection.pos), isTrue);
      expect(sections.contains(HomeSection.reports), isTrue);
      expect(sections.contains(HomeSection.settings), isFalse);
      expect(sections.contains(HomeSection.backup), isFalse);
      expect(sections.contains(HomeSection.branches), isFalse);
      expect(sections.contains(HomeSection.audit), isFalse);
      expect(can(manager, AppPermission.manageSettings), isFalse);
    });

    test('employee drawers contain no system entries', () {
      const systemNavIds = <String>{
        'settings',
        'data',
        'backup',
        'public_backup',
        'tools',
        'users',
        'branches',
        'subscription',
        'audit',
        'notifications',
        'reminders',
        'update',
        'about',
        'license_alerts',
        'hub_mode',
        'server_connection',
        'plan_license',
        'app_lock',
        'erp_extras',
        'kiosk',
        'customer_display',
        'tv',
      };
      for (final role in <UserRole>[
        UserRole.employee,
        UserRole.cashier,
        UserRole.kitchen,
        UserRole.waiter,
        UserRole.pharmacist,
        UserRole.stockkeeper,
        UserRole.receptionist,
        UserRole.coach,
        UserRole.accountant,
        UserRole.branch_manager,
      ]) {
        final ids = _navIds(_user(role), BusinessTemplate.restaurant).toSet();
        expect(ids.intersection(systemNavIds), isEmpty, reason: role.name);
      }
      final adminIds = _navIds(_user(UserRole.admin), BusinessTemplate.restaurant).toSet();
      expect(adminIds.contains('settings'), isTrue);
      expect(adminIds.contains('update'), isTrue);
      expect(adminIds.contains('server_connection'), isTrue);
      expect(adminIds.contains('hub_mode'), isFalse, reason: 'network settings live in the server app');
    });
  });

  group('direct navigation is blocked for unauthorized sections', () {
    test('each role is denied sections outside its work', () {
      expect(
        canAccessSection(_user(UserRole.cashier), HomeSection.kitchen, BusinessTemplate.restaurant),
        isFalse,
      );
      expect(
        canAccessSection(_user(UserRole.kitchen), HomeSection.pos, BusinessTemplate.restaurant),
        isFalse,
      );
      expect(
        canAccessSection(_user(UserRole.waiter), HomeSection.pos, BusinessTemplate.restaurant),
        isFalse,
      );
      expect(
        canAccessSection(_user(UserRole.stockkeeper), HomeSection.pos, BusinessTemplate.pharmacy),
        isFalse,
      );
      expect(
        canAccessSection(_user(UserRole.pharmacist), HomeSection.settings, BusinessTemplate.pharmacy),
        isFalse,
      );
      expect(
        canAccessSection(_user(UserRole.employee), HomeSection.reports, BusinessTemplate.library),
        isFalse,
      );
      expect(
        canAccessSection(_user(UserRole.employee, active: false), HomeSection.pos, BusinessTemplate.library),
        isFalse,
      );
      expect(canAccessSection(null, HomeSection.pos, BusinessTemplate.library), isFalse);
    });
  });
}
