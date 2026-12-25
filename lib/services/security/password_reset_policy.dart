import '../../models/user.dart';

/// نتيجة فحص طلب إعادة تعيين كلمة المرور.
enum PasswordResetCheck {
  ok,
  deviceNotManager,
  usernameRequired,
  userNotFound,
  passwordTooShort,
  passwordMismatch,
}

/// قواعد خالصة (بدون قاعدة بيانات وبدون واجهة) لإعادة تعيين كلمة المرور
/// من جهاز المدير/السيرفر.
class PasswordResetPolicy {
  PasswordResetPolicy._();

  static const int minPasswordLength = 6;

  /// إعادة التعيين متاحة فقط على جهاز المدير/السيرفر:
  /// الجهاز مش مضبوط كعميل لسيرفر، وعليه حساب مدير/مسؤول محلي على الأقل.
  static bool canResetOnDevice({
    required bool isClientDevice,
    required bool hasManagerAccount,
  }) =>
      !isClientDevice && hasManagerAccount;

  /// المدير يقدر يعيد تعيين كلمة مرور أي مستخدم محلي موجود.
  static bool canResetUser(User? user) => user != null;

  static PasswordResetCheck checkUsername(String? username) {
    if (username == null || username.trim().isEmpty) {
      return PasswordResetCheck.usernameRequired;
    }
    return PasswordResetCheck.ok;
  }

  static PasswordResetCheck checkNewPassword({
    required String? password,
    required String? confirmPassword,
  }) {
    if (password == null || password.length < minPasswordLength) {
      return PasswordResetCheck.passwordTooShort;
    }
    if (password != (confirmPassword ?? '')) {
      return PasswordResetCheck.passwordMismatch;
    }
    return PasswordResetCheck.ok;
  }

  /// فحص كامل لطلب إعادة التعيين بالترتيب: الجهاز، اسم المستخدم، وجود الحساب، كلمة المرور.
  static PasswordResetCheck checkRequest({
    required bool isClientDevice,
    required bool hasManagerAccount,
    required String? username,
    required User? user,
    required String? newPassword,
    required String? confirmPassword,
  }) {
    if (!canResetOnDevice(
      isClientDevice: isClientDevice,
      hasManagerAccount: hasManagerAccount,
    )) {
      return PasswordResetCheck.deviceNotManager;
    }
    final usernameCheck = checkUsername(username);
    if (usernameCheck != PasswordResetCheck.ok) return usernameCheck;
    if (!canResetUser(user)) return PasswordResetCheck.userNotFound;
    return checkNewPassword(password: newPassword, confirmPassword: confirmPassword);
  }

  /// أكواد ثابتة ومستقرة لكل نتيجة.
  static String code(PasswordResetCheck check) {
    switch (check) {
      case PasswordResetCheck.ok:
        return 'OK';
      case PasswordResetCheck.deviceNotManager:
        return 'RESET_MANAGER_DEVICE_ONLY';
      case PasswordResetCheck.usernameRequired:
        return 'USERNAME_REQUIRED';
      case PasswordResetCheck.userNotFound:
        return 'USER_NOT_FOUND';
      case PasswordResetCheck.passwordTooShort:
        return 'PASSWORD_TOO_SHORT';
      case PasswordResetCheck.passwordMismatch:
        return 'PASSWORD_MISMATCH';
    }
  }
}
