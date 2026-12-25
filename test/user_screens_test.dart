import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/auth_repository.dart';
import 'package:library_management/data/repositories/settings_repository.dart';
import 'package:library_management/domain/verticals/business_template.dart';
import 'package:library_management/models/user.dart';
import 'package:library_management/navigation/app_nav.dart';
import 'package:library_management/navigation/home_section.dart';
import 'package:library_management/services/security/permissions.dart';
import 'package:library_management/services/sync/hub_permissions.dart';
import 'package:library_management/services/sync/lan_sync_hub.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

User _user(UserRole role, {Set<String>? screens}) => User(
      id: 7,
      username: 'u',
      passwordHash: 'h',
      passwordSalt: 's',
      role: role,
      allowedScreens: screens,
      isActive: true,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

List<String> _navIds(User user, BusinessTemplate template) {
  final sections = visibleSectionsFor(user, template);
  return <String>[
    for (final group in visibleAppNavGroups(user, sections, template))
      for (final entry in group.entries) entry.id,
  ];
}

void main() {
  group('per-user screens chosen by the manager', () {
    test('no custom list keeps the role screens', () {
      final user = _user(UserRole.cashier);
      expect(usesCustomScreens(user), isFalse);
      expect(visibleSectionsFor(user, BusinessTemplate.restaurant),
          <HomeSection>[HomeSection.pos, HomeSection.sales]);
    });

    test('custom list replaces role screens, pages included', () {
      final user = _user(UserRole.cashier, screens: <String>{'products', 'stocktake', 'inventory'});
      final sections = visibleSectionsFor(user, BusinessTemplate.library);
      expect(sections, containsAll(<HomeSection>[HomeSection.products, HomeSection.inventory]));
      expect(sections.contains(HomeSection.pos), isFalse);
      final ids = _navIds(user, BusinessTemplate.library);
      expect(ids, containsAll(<String>['products', 'inventory', 'stocktake']));
      expect(ids.contains('pos'), isFalse);
      expect(ids.contains('daily_summary'), isFalse);
      expect(can(user, AppPermission.manageInventory), isTrue);
      expect(can(user, AppPermission.manageSales), isFalse);
      expect(can(user, AppPermission.selfAttendance), isTrue);
    });

    test('manager-only screens can never be granted to staff', () {
      final user = _user(UserRole.employee, screens: <String>{'settings', 'users', 'backup', 'pos'});
      final sections = visibleSectionsFor(user, BusinessTemplate.library);
      expect(sections, <HomeSection>[HomeSection.pos]);
      expect(can(user, AppPermission.manageSettings), isFalse);
      expect(can(user, AppPermission.manageUsers), isFalse);
    });

    test('screens disabled for the business type stay hidden', () {
      final user = _user(UserRole.employee, screens: <String>{'kitchen', 'pos'});
      final sections = visibleSectionsFor(user, BusinessTemplate.pharmacy);
      expect(sections.contains(HomeSection.kitchen), isFalse);
    });

    test('general managers ignore any custom list', () {
      final user = _user(UserRole.superAdmin, screens: <String>{'pos'});
      expect(usesCustomScreens(user), isFalse);
      expect(visibleSectionsFor(user, BusinessTemplate.library).length, greaterThan(5));
    });

    test('empty custom list shows nothing', () {
      final user = _user(UserRole.employee, screens: <String>{});
      expect(visibleSectionsFor(user, BusinessTemplate.library), isEmpty);
      expect(_navIds(user, BusinessTemplate.library), isEmpty);
    });

    test('allowed screens round-trip through the users row', () {
      final user = _user(UserRole.cashier, screens: <String>{'pos', 'clients'});
      final back = User.fromMap(user.toMap());
      expect(back.allowedScreens, <String>{'pos', 'clients'});
      final plain = User.fromMap(_user(UserRole.cashier).toMap());
      expect(plain.allowedScreens, isNull);
    });

    test('role defaults are a usable starting point', () {
      expect(defaultScreensForRole(UserRole.cashier), containsAll(<String>['pos', 'sales']));
      expect(defaultScreensForRole(UserRole.cashier).contains('settings'), isFalse);
    });
  });

  group('network server enforces the chosen screens', () {
    test('table access follows the custom list', () {
      final screens = <String>{'products'};
      expect(HubPermissions.canWriteTable(UserRole.cashier, 'sales'), isTrue);
      expect(
        HubPermissions.canWriteTable(UserRole.cashier, 'sales', allowedScreens: screens),
        isFalse,
      );
      expect(
        HubPermissions.canWriteTable(UserRole.cashier, 'products', allowedScreens: screens),
        isTrue,
      );
    });

    test('pull uses the list saved by the manager, without a new login', () async {
      sqfliteFfiInit();
      final db = await AppDatabase.open(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
      final hub = LanSyncHub(appDatabase: db, settingsRepository: SettingsRepository(db));
      await hub.ensureDeviceId();
      final auth = AuthRepository(db);
      final cashier = await auth.createUser(
        username: 'cashier1',
        password: 'secret123',
        role: UserRole.cashier,
      );
      await auth.updateAllowedScreens(cashier.id!, <String>{'products'});
      final stored = await auth.getById(cashier.id!);
      expect(stored!.allowedScreens, <String>{'products'});
      final changes = await hub.collectChangesSince(
        DateTime.fromMillisecondsSinceEpoch(0),
        role: UserRole.cashier,
        allowedScreens: stored.allowedScreens,
      );
      expect(changes.where((c) => c['table'] == 'sales'), isEmpty);
      await auth.updateAllowedScreens(cashier.id!, null);
      expect((await auth.getById(cashier.id!))!.allowedScreens, isNull);
      await hub.dispose();
      await db.close();
    });
  });
}
