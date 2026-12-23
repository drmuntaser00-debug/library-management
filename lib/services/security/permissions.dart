import '../../models/user.dart';
import '../../navigation/home_section.dart';

/// الصلاحيات الدقيقة داخل النظام. كل دور يحصل على مجموعة منها.
enum AppPermission {
  viewDashboard,
  manageSales,
  manageProducts,
  manageSubscribers,
  manageDebts,
  manageEmployees,
  viewReports,
  managePlans,
  manageUsers,
  manageBranches,
  manageInventory,
  manageSettings,
  manageData,
  manageTools,
  managePurchases,
  viewAudit,
  manageSubscription,
  manageLoyalty,
  viewKitchen,
}

/// صلاحيات كل دور: الموظف تشغيل يومي فقط، المدير كل شيء عدا إدارة المستخدمين،
/// والمسؤول العام كل الصلاحيات.
Set<AppPermission> permissionsForRole(UserRole role) {
  switch (role) {
    case UserRole.superAdmin:
      return Set<AppPermission>.from(AppPermission.values);
    case UserRole.admin:
      return Set<AppPermission>.from(AppPermission.values)
        ..remove(AppPermission.manageUsers);
    case UserRole.employee:
      return <AppPermission>{
        AppPermission.viewDashboard,
        AppPermission.manageSales,
        AppPermission.manageProducts,
        AppPermission.manageSubscribers,
        AppPermission.manageDebts,
        AppPermission.manageLoyalty,
        AppPermission.viewKitchen,
      };
  }
}

/// هل يملك المستخدم هذه الصلاحية؟ المستخدم الموقوف أو غير المسجل لا يملك شيئاً.
bool can(User? user, AppPermission permission) {
  if (user == null || !user.isActive) return false;
  return permissionsForRole(user.role).contains(permission);
}

/// الصلاحية المطلوبة لفتح كل قسم في الواجهة الرئيسية.
AppPermission permissionForSection(HomeSection section) {
  switch (section) {
    case HomeSection.dashboard:
      return AppPermission.viewDashboard;
    case HomeSection.clients:
      return AppPermission.manageSubscribers;
    case HomeSection.pos:
      return AppPermission.manageSales;
    case HomeSection.products:
      return AppPermission.manageProducts;
    case HomeSection.debts:
      return AppPermission.manageDebts;
    case HomeSection.employees:
      return AppPermission.manageEmployees;
    case HomeSection.reports:
      return AppPermission.viewReports;
    case HomeSection.plans:
      return AppPermission.managePlans;
    case HomeSection.users:
      return AppPermission.manageUsers;
    case HomeSection.branches:
      return AppPermission.manageBranches;
    case HomeSection.inventory:
      return AppPermission.manageInventory;
    case HomeSection.sales:
      return AppPermission.manageSales;
    case HomeSection.tables:
      return AppPermission.manageSales;
    case HomeSection.tools:
      return AppPermission.manageTools;
    case HomeSection.settings:
      return AppPermission.manageSettings;
    case HomeSection.data:
      return AppPermission.manageSettings;
    case HomeSection.kitchen:
      return AppPermission.viewKitchen;
    case HomeSection.purchases:
      return AppPermission.managePurchases;
    case HomeSection.loyalty:
      return AppPermission.manageLoyalty;
    case HomeSection.audit:
      return AppPermission.viewAudit;
    case HomeSection.subscription:
      return AppPermission.manageSubscription;
    case HomeSection.backup:
      return AppPermission.manageData;
  }
}
