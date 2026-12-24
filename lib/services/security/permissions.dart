import '../../domain/verticals/app_module.dart';
import '../../domain/verticals/business_template.dart';
import '../../domain/verticals/job_titles.dart';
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
  viewPrices,
}

/// صلاحيات كل دور حسب الوظيفة.
Set<AppPermission> permissionsForRole(UserRole role) {
  switch (role) {
    case UserRole.superAdmin:
      return Set<AppPermission>.from(AppPermission.values);
    case UserRole.admin:
      return Set<AppPermission>.from(AppPermission.values)
        ..remove(AppPermission.manageUsers);
    case UserRole.branch_manager:
      return Set<AppPermission>.from(AppPermission.values)
        ..remove(AppPermission.manageUsers)
        ..remove(AppPermission.manageBranches);
    case UserRole.employee:
      return <AppPermission>{
        AppPermission.viewDashboard,
        AppPermission.manageSales,
        AppPermission.manageProducts,
        AppPermission.manageSubscribers,
        AppPermission.manageDebts,
        AppPermission.manageLoyalty,
        AppPermission.viewKitchen,
        AppPermission.viewPrices,
      };
    case UserRole.cashier:
      return <AppPermission>{AppPermission.manageSales, AppPermission.viewPrices};
    case UserRole.kitchen:
      return <AppPermission>{AppPermission.viewKitchen};
    case UserRole.waiter:
      return <AppPermission>{
        AppPermission.manageSales,
        AppPermission.viewKitchen,
        AppPermission.viewPrices,
      };
    case UserRole.pharmacist:
      return <AppPermission>{
        AppPermission.manageSales,
        AppPermission.manageProducts,
        AppPermission.manageInventory,
        AppPermission.viewPrices,
      };
    case UserRole.stockkeeper:
      return <AppPermission>{
        AppPermission.manageProducts,
        AppPermission.manageInventory,
        AppPermission.managePurchases,
        AppPermission.viewPrices,
      };
    case UserRole.receptionist:
      return <AppPermission>{
        AppPermission.viewDashboard,
        AppPermission.manageSubscribers,
        AppPermission.manageSales,
        AppPermission.manageDebts,
        AppPermission.viewPrices,
      };
    case UserRole.coach:
      return <AppPermission>{AppPermission.viewDashboard, AppPermission.viewPrices};
    case UserRole.accountant:
      return <AppPermission>{
        AppPermission.viewDashboard,
        AppPermission.viewReports,
        AppPermission.manageDebts,
        AppPermission.viewPrices,
      };
  }
}

/// هل يملك المستخدم هذه الصلاحية؟ المستخدم الموقوف أو غير المسجل لا يملك شيئاً.
bool can(User? user, AppPermission? permission) {
  if (user == null || !user.isActive || permission == null) return false;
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

AppModule moduleForSection(HomeSection section) {
  switch (section) {
    case HomeSection.dashboard:
      return AppModule.dashboard;
    case HomeSection.clients:
      return AppModule.clients;
    case HomeSection.pos:
      return AppModule.pos;
    case HomeSection.products:
      return AppModule.products;
    case HomeSection.debts:
      return AppModule.debts;
    case HomeSection.employees:
      return AppModule.employees;
    case HomeSection.reports:
      return AppModule.reports;
    case HomeSection.plans:
      return AppModule.plans;
    case HomeSection.users:
      return AppModule.users;
    case HomeSection.branches:
      return AppModule.branches;
    case HomeSection.inventory:
      return AppModule.inventory;
    case HomeSection.sales:
      return AppModule.sales;
    case HomeSection.tables:
      return AppModule.tables;
    case HomeSection.tools:
      return AppModule.tools;
    case HomeSection.settings:
      return AppModule.settings;
    case HomeSection.data:
      return AppModule.data;
    case HomeSection.kitchen:
      return AppModule.kitchen;
    case HomeSection.purchases:
      return AppModule.purchases;
    case HomeSection.loyalty:
      return AppModule.loyalty;
    case HomeSection.audit:
      return AppModule.audit;
    case HomeSection.subscription:
      return AppModule.subscription;
    case HomeSection.backup:
      return AppModule.backup;
  }
}

/// الأقسام الظاهرة لمستخدم حسب دوره ونشاطه (النشاط + الصلاحية).
List<HomeSection> visibleSectionsFor(User? user, BusinessTemplate template) {
  if (user == null || !user.isActive) return const <HomeSection>[];
  final modules = modulesForTemplate(template);
  final sections = <HomeSection>[];
  for (final section in HomeSection.values) {
    if (modules[moduleForSection(section)] != true) continue;
    if (!can(user, permissionForSection(section))) continue;
    sections.add(section);
  }
  return sections;
}

/// شاشة البداية التي يهبط عليها صاحب وظيفة معيّنة (أو null لغير المعروف).
HomeSection? jobTitleLandingFor(String? businessId, String? jobTitle) {
  return findJobTitlePreset(businessId, jobTitle)?.landing;
}

/// الشاشة الأولى المفضلة لكل دور بعد الدخول.
HomeSection? preferredSectionForRole(UserRole role) {
  switch (role) {
    case UserRole.kitchen:
      return HomeSection.kitchen;
    case UserRole.waiter:
      return HomeSection.tables;
    case UserRole.cashier:
    case UserRole.pharmacist:
    case UserRole.employee:
      return HomeSection.pos;
    case UserRole.stockkeeper:
      return HomeSection.products;
    case UserRole.receptionist:
      return HomeSection.clients;
    case UserRole.accountant:
      return HomeSection.reports;
    case UserRole.coach:
    case UserRole.admin:
    case UserRole.branch_manager:
    case UserRole.superAdmin:
      return HomeSection.dashboard;
  }
}

HomeSection? landingSectionFor(
  User? user,
  List<HomeSection> sections, {
  String? businessId,
}) {
  if (sections.isEmpty) return null;
  // الوظيفة المختارة للمستخدم تحدد شاشة البداية (مثال: شيف ← شاشة المطبخ، كاشير ← نقطة البيع).
  if (user != null) {
    final byJobTitle = jobTitleLandingFor(businessId, user.jobTitle);
    if (byJobTitle != null && sections.contains(byJobTitle)) return byJobTitle;
  }
  final preferred = user == null ? null : preferredSectionForRole(user.role);
  if (preferred != null && sections.contains(preferred)) return preferred;
  return sections.first;
}
