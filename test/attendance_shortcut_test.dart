import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/domain/verticals/business_template.dart';
import 'package:library_management/models/user.dart';
import 'package:library_management/navigation/app_nav.dart';
import 'package:library_management/navigation/attendance_shortcut_nav.dart';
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

List<String> _navIds(User user, BusinessTemplate template) {
  final groups = withSelfAttendanceGroup(
    visibleAppNavGroups(user, visibleSectionsFor(user, template), template),
    user,
  );
  return <String>[
    for (final group in groups)
      for (final entry in group.entries) entry.id,
  ];
}

void main() {
  group('self attendance permission', () {
    test('every active staff role can check itself in; the server account and inactive users cannot', () {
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
        expect(can(user, AppPermission.selfAttendance), isTrue, reason: role.name);
        expect(canUseSelfAttendance(user), isTrue, reason: role.name);
      }
      expect(canUseSelfAttendance(_user(UserRole.admin)), isFalse);
      expect(canUseSelfAttendance(_user(UserRole.superAdmin)), isFalse);
      expect(canUseSelfAttendance(_user(UserRole.employee, active: false)), isFalse);
      expect(canUseSelfAttendance(null), isFalse);
    });

    test('existing role permissions are otherwise unchanged', () {
      expect(can(_user(UserRole.cashier), AppPermission.manageSales), isTrue);
      expect(can(_user(UserRole.cashier), AppPermission.viewReports), isFalse);
      expect(can(_user(UserRole.kitchen), AppPermission.viewPrices), isFalse);
      expect(can(_user(UserRole.employee), AppPermission.manageSettings), isFalse);
      expect(can(_user(UserRole.admin), AppPermission.manageUsers), isFalse);
      expect(permissionsForRole(UserRole.superAdmin).length, AppPermission.values.length);
    });
  });

  group('check-in shortcut in the drawer', () {
    test('staff get the shortcut first; roles without an employees group get a pinned one', () {
      final cookIds = _navIds(_user(UserRole.kitchen), BusinessTemplate.restaurant);
      expect(cookIds.first, 'attendance_checkin');
      expect(cookIds.contains('kitchen'), isTrue);

      final cashierIds = _navIds(_user(UserRole.cashier), BusinessTemplate.restaurant);
      expect(cashierIds.first, 'attendance_checkin');

      final waiterIds = _navIds(_user(UserRole.waiter), BusinessTemplate.restaurant);
      expect(waiterIds.first, 'attendance_checkin');

      final manager = _user(UserRole.branch_manager);
      final managerGroups = withSelfAttendanceGroup(
        visibleAppNavGroups(
          manager,
          visibleSectionsFor(manager, BusinessTemplate.restaurant),
          BusinessTemplate.restaurant,
        ),
        manager,
      );
      final peopleGroup = managerGroups.firstWhere((group) => group.group == AppNavGroup.people);
      expect(peopleGroup.entries.first.id, 'attendance_checkin');
    });

    test('the server account and inactive users never get the shortcut', () {
      expect(_navIds(_user(UserRole.admin), BusinessTemplate.restaurant),
          isNot(contains('attendance_checkin')));
      expect(_navIds(_user(UserRole.superAdmin), BusinessTemplate.restaurant),
          isNot(contains('attendance_checkin')));
      expect(_navIds(_user(UserRole.cashier, active: false), BusinessTemplate.restaurant),
          isNot(contains('attendance_checkin')));
      final admin = _user(UserRole.admin);
      final groups = visibleAppNavGroups(
        admin,
        visibleSectionsFor(admin, BusinessTemplate.restaurant),
        BusinessTemplate.restaurant,
      );
      expect(withSelfAttendanceGroup(groups, admin), same(groups));
    });
  });
}
