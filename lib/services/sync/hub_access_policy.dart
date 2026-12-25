import '../../models/user.dart';
import 'hub_server_account.dart';

/// نتيجة قرار السماح بالدخول على المركز.
enum HubLoginVerdict {
  allowed,

  /// حساب مدير: مسموح فقط من جهاز السيرفر نفسه.
  managerFromOtherDevice,

  /// حساب السيرفر: مسموح فقط من الجهاز اللي شغّال عليه السيرفر.
  serverFromOtherDevice,
}

/// سياسة الدخول على المركز:
/// - حساب السيرفر (الجهاز) منفصل عن حسابات الأشخاص، ويدخل فقط من جهاز السيرفر.
/// - حسابات المدراء (مدير عام/مدير) تدخل فقط من جهاز السيرفر.
/// - مدير الفرع وباقي الموظفين يدخلوا من أي جهاز على الشبكة.
class HubAccessPolicy {
  HubAccessPolicy._();

  static const Set<UserRole> managerRoles = <UserRole>{
    UserRole.superAdmin,
    UserRole.admin,
  };

  static bool isManagerRole(UserRole role) => managerRoles.contains(role);

  static HubLoginVerdict decide({
    required bool isServerAccount,
    required UserRole role,
    required bool fromServerDevice,
    bool managerDeviceAllowed = false,
  }) {
    if (isServerAccount) {
      return fromServerDevice
          ? HubLoginVerdict.allowed
          : HubLoginVerdict.serverFromOtherDevice;
    }
    if (isManagerRole(role) && !fromServerDevice && !managerDeviceAllowed) {
      return HubLoginVerdict.managerFromOtherDevice;
    }
    return HubLoginVerdict.allowed;
  }

  static HubLoginVerdict decideForUser({
    required String? username,
    required UserRole role,
    required bool fromServerDevice,
    bool managerDeviceAllowed = false,
  }) =>
      decide(
        isServerAccount: HubServerAccount.isReservedUsername(username),
        role: role,
        fromServerDevice: fromServerDevice,
        managerDeviceAllowed: managerDeviceAllowed,
      );

  static String errorCode(HubLoginVerdict verdict) {
    switch (verdict) {
      case HubLoginVerdict.allowed:
        return '';
      case HubLoginVerdict.managerFromOtherDevice:
        return 'MANAGER_SERVER_DEVICE_ONLY';
      case HubLoginVerdict.serverFromOtherDevice:
        return 'SERVER_ACCOUNT_SERVER_DEVICE_ONLY';
    }
  }

  /// عنوان محلي يعني أن الطلب جاء من نفس الجهاز اللي شغّال عليه السيرفر
  /// (هاتف أو كمبيوتر — المهم إنه هو جهاز السيرفر).
  static bool isLocalAddress(String address) {
    final value = address.trim().toLowerCase();
    if (value.isEmpty) return false;
    if (value == '::1' || value == 'localhost') return true;
    if (value == '127.0.0.1' || value.startsWith('127.')) return true;
    if (value == '::ffff:127.0.0.1' || value.startsWith('::ffff:127.')) return true;
    return false;
  }

  /// هل الطلب من جهاز السيرفر؟ (عنوان محلي + بصمة الجهاز مطابقة لجهاز السيرفر)
  static bool isFromServerDevice({
    required String remoteAddress,
    required String requestDeviceId,
    required String serverDeviceId,
    bool serverDeviceIdKnown = true,
  }) {
    // لو العنوان غير معروف (استدعاء داخلي بدون شبكة) نعتبره جهاز السيرفر.
    if (remoteAddress.trim().isEmpty) return true;
    if (!isLocalAddress(remoteAddress)) return false;
    final requested = requestDeviceId.trim();
    if (!serverDeviceIdKnown) return true;
    if (requested.isEmpty) return true;
    return requested == serverDeviceId.trim();
  }
}
