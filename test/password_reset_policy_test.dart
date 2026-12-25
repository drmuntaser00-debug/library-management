import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/auth_repository.dart';
import 'package:library_management/models/user.dart';
import 'package:library_management/services/security/password_reset_policy.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

User _user({
  int? id = 1,
  String username = 'admin',
  UserRole role = UserRole.admin,
}) =>
    User(
      id: id,
      username: username,
      passwordHash: 'hash',
      passwordSalt: 'salt',
      role: role,
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

void main() {
  group('PasswordResetPolicy.device', () {
    test('allowed only on the manager/server device with a manager account', () {
      expect(
        PasswordResetPolicy.canResetOnDevice(isClientDevice: false, hasManagerAccount: true),
        isTrue,
      );
      expect(
        PasswordResetPolicy.canResetOnDevice(isClientDevice: true, hasManagerAccount: true),
        isFalse,
      );
      expect(
        PasswordResetPolicy.canResetOnDevice(isClientDevice: false, hasManagerAccount: false),
        isFalse,
      );
    });

    test('client device is refused before anything else', () {
      final check = PasswordResetPolicy.checkRequest(
        isClientDevice: true,
        hasManagerAccount: true,
        username: 'cashier',
        user: _user(username: 'cashier', role: UserRole.cashier),
        newPassword: 'newpass1',
        confirmPassword: 'newpass1',
      );
      expect(check, PasswordResetCheck.deviceNotManager);
      expect(PasswordResetPolicy.code(check), 'RESET_MANAGER_DEVICE_ONLY');
    });
  });

  group('PasswordResetPolicy.username', () {
    test('empty or blank username is rejected', () {
      expect(PasswordResetPolicy.checkUsername(null), PasswordResetCheck.usernameRequired);
      expect(PasswordResetPolicy.checkUsername('   '), PasswordResetCheck.usernameRequired);
    });

    test('unknown user is rejected', () {
      final check = PasswordResetPolicy.checkRequest(
        isClientDevice: false,
        hasManagerAccount: true,
        username: 'ghost',
        user: null,
        newPassword: 'newpass1',
        confirmPassword: 'newpass1',
      );
      expect(check, PasswordResetCheck.userNotFound);
      expect(PasswordResetPolicy.code(check), 'USER_NOT_FOUND');
    });

    test('manager can reset any existing local user', () {
      final check = PasswordResetPolicy.checkRequest(
        isClientDevice: false,
        hasManagerAccount: true,
        username: 'cashier',
        user: _user(id: 5, username: 'cashier', role: UserRole.cashier),
        newPassword: 'newpass1',
        confirmPassword: 'newpass1',
      );
      expect(check, PasswordResetCheck.ok);
      expect(PasswordResetPolicy.code(check), 'OK');
    });
  });

  group('PasswordResetPolicy.password', () {
    test('short password is rejected', () {
      expect(
        PasswordResetPolicy.checkNewPassword(password: '12345', confirmPassword: '12345'),
        PasswordResetCheck.passwordTooShort,
      );
      expect(
        PasswordResetPolicy.checkNewPassword(password: null, confirmPassword: null),
        PasswordResetCheck.passwordTooShort,
      );
    });

    test('mismatched confirmation is rejected', () {
      expect(
        PasswordResetPolicy.checkNewPassword(password: 'newpass1', confirmPassword: 'newpass2'),
        PasswordResetCheck.passwordMismatch,
      );
      expect(
        PasswordResetPolicy.checkNewPassword(password: 'newpass1', confirmPassword: null),
        PasswordResetCheck.passwordMismatch,
      );
    });

    test('six characters with matching confirmation is accepted', () {
      expect(
        PasswordResetPolicy.checkNewPassword(password: '123456', confirmPassword: '123456'),
        PasswordResetCheck.ok,
      );
    });
  });

  group('PasswordResetPolicy with AuthRepository', () {
    sqfliteFfiInit();

    late AppDatabase database;
    late AuthRepository authRepository;

    setUp(() async {
      database = await AppDatabase.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      authRepository = AuthRepository(database);
    });

    tearDown(() async {
      await database.close();
    });

    test('reset updates the salted hash and the new password logs in', () async {
      final admin = await authRepository.createUser(
        username: 'admin',
        password: 'oldpass1',
        role: UserRole.admin,
      );
      expect(admin.id, isNotNull);

      final users = await authRepository.listUsers();
      final target = (await authRepository.findByUsername('admin'))!;
      final check = PasswordResetPolicy.checkRequest(
        isClientDevice: false,
        hasManagerAccount: users.any((user) => user.role.isGeneralManager),
        username: 'admin',
        user: target,
        newPassword: 'newpass1',
        confirmPassword: 'newpass1',
      );
      expect(check, PasswordResetCheck.ok);

      await authRepository.updatePassword(target.id!, 'newpass1');
      expect(await authRepository.authenticate('admin', 'oldpass1'), isNull);
      final signedIn = await authRepository.authenticate('admin', 'newpass1');
      expect(signedIn, isNotNull);
      expect(signedIn!.passwordHash, isNot(target.passwordHash));
    });
  });
}
