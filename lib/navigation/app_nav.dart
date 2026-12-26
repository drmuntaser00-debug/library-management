import 'package:flutter/material.dart';

import '../domain/verticals/business_template.dart';
import '../l10n/app_strings.dart';
import '../l10n/saas_strings.dart';
import '../models/user.dart';
import '../screens/accounting/accounting_screen.dart';
import '../screens/appointments/appointments_screen.dart';
import '../screens/attendance_screen.dart';
import '../screens/daily_summary_screen.dart';
import '../screens/erp_settings_screen.dart';
import '../screens/extras/app_lock_settings_screen.dart';
import '../screens/extras/cheques_installments_screen.dart';
import '../screens/extras/customer_groups_screen.dart';
import '../screens/extras/license_alerts_screen.dart';
import '../screens/extras/product_images_screen.dart';
import '../screens/extras/report_builder_screen.dart';
import '../screens/extras/shifts_screen.dart';
import '../screens/extras/stocktake_screen.dart';
import '../screens/extras/supplier_docs_screen.dart';
import '../screens/extras/tv_dashboard_screen.dart';
import '../screens/hotel/hotel_screen.dart';
import '../screens/kiosk_screen.dart';
import '../screens/kpi/kpi_dashboard_screen.dart';
import '../screens/licensing/plan_license_screen.dart';
import '../screens/notifications_screen.dart';
import '../screens/orders_screen.dart';
import '../screens/public_backup_screen.dart';
import '../screens/server_connection_screen.dart';
import '../screens/settings/about_app_screen.dart';
import '../screens/store/online_store_screen.dart';
import '../screens/study_cafe/study_cafe_home_screen.dart';
import '../screens/update_screen.dart';
import '../screens/user_activity_report_screen.dart';
import '../screens/waiter_mode_screen.dart';
import '../screens/workshop/work_orders_screen.dart';
import '../screens/clinic/clinic_screen.dart';
import '../screens/clinic/clinic_setup_screens.dart';
import '../screens/restaurant/restaurant_screens.dart';
import '../screens/clinic/clinic_display_screen.dart';
import '../screens/clinic/patient_files_screen.dart';
import '../services/platform/desktop_platform.dart';
import '../services/security/permissions.dart';
import '../state/app_settings_state.dart';
import 'home_section.dart';
import '../domain/verticals/activity_layout.dart';

/// مجموعات القائمة الجانبية وخريطة التطبيق.
enum AppNavGroup { home, sales, inventory, customers, kitchen, people, finance, tools, settings }

extension AppNavGroupInfo on AppNavGroup {
  String get titleKey {
    switch (this) {
      case AppNavGroup.home:
        return 'nav_group_home';
      case AppNavGroup.sales:
        return 'nav_group_sales';
      case AppNavGroup.inventory:
        return 'nav_group_inventory';
      case AppNavGroup.customers:
        return 'nav_group_customers';
      case AppNavGroup.kitchen:
        return 'nav_group_kitchen';
      case AppNavGroup.people:
        return 'nav_group_people';
      case AppNavGroup.finance:
        return 'nav_group_finance';
      case AppNavGroup.tools:
        return 'nav_group_tools';
      case AppNavGroup.settings:
        return 'nav_group_settings';
    }
  }

  String get descKey => '${titleKey}_desc';

  IconData get icon {
    switch (this) {
      case AppNavGroup.home:
        return Icons.dashboard_outlined;
      case AppNavGroup.sales:
        return Icons.point_of_sale_outlined;
      case AppNavGroup.inventory:
        return Icons.inventory_2_outlined;
      case AppNavGroup.customers:
        return Icons.people_alt_outlined;
      case AppNavGroup.kitchen:
        return Icons.soup_kitchen_outlined;
      case AppNavGroup.people:
        return Icons.badge_outlined;
      case AppNavGroup.finance:
        return Icons.account_balance_wallet_outlined;
      case AppNavGroup.tools:
        return Icons.build_outlined;
      case AppNavGroup.settings:
        return Icons.settings_outlined;
    }
  }
}

/// عنصر تنقل: إما قسم داخل الشاشة الرئيسية أو شاشة تُفتح فوقها.
class AppNavEntry {
  AppNavEntry.section({
    required this.id,
    required this.titleKey,
    required this.icon,
    required HomeSection section,
    this.permission,
  })  : section = section,
        builder = null,
        gatedBySection = null,
        when = null,
        desktopOnly = false,
        grantOnly = false,
        titleOverride = null;

  AppNavEntry.page({
    required this.id,
    required this.titleKey,
    required this.icon,
    required this.builder,
    this.permission,
    this.gatedBySection,
    this.when,
    this.desktopOnly = false,
    this.grantOnly = false,
  })  : section = null,
        titleOverride = null;

  AppNavEntry._renamed(AppNavEntry from, String this.titleOverride)
      : id = from.id,
        titleKey = from.titleKey,
        icon = from.icon,
        section = from.section,
        builder = from.builder,
        permission = from.permission,
        gatedBySection = from.gatedBySection,
        when = from.when,
        desktopOnly = from.desktopOnly,
        grantOnly = from.grantOnly;

  /// نفس العنصر باسم النشاط (زي «المرضى» بدل «العملاء»).
  AppNavEntry renamed(String? key) => key == null ? this : AppNavEntry._renamed(this, key);

  /// اسم العنصر في النشاط الحالي (لو التصميم المخصص اداله اسم).
  final String? titleOverride;

  final String id;
  final String titleKey;
  final IconData icon;
  final HomeSection? section;
  final WidgetBuilder? builder;
  final AppPermission? permission;
  final HomeSection? gatedBySection;
  final bool Function(BusinessTemplate template)? when;
  /// شاشة لويندوز بس (زي شاشة السيرفر للكمبيوتر).
  final bool desktopOnly;

  /// صلاحية جوه شاشة تانية (زي محطة المعمل جوه مسار المرضى): بتظهر في
  /// اختيار شاشات الموظف بس، ومش بتظهر كعنصر لوحدها في القائمة.
  final bool grantOnly;

  bool isVisible(User? user, List<HomeSection> sections, BusinessTemplate template) {
    if (section != null) return sections.contains(section);
    if (grantOnly) return false;
    if (desktopOnly && !isDesktopPlatform) return false;
    if (usesCustomScreens(user)) {
      // شاشات الموظف اللي حددها المدير: الصفحة تظهر لو متاحة للنشاط ومسموحة له.
      if (!screenGranted(user, id)) return false;
      final gate = gatedBySection;
      if (gate != null && modulesForTemplate(template)[moduleForSection(gate)] != true) {
        return false;
      }
      if (when != null && !when!(template)) return false;
      return true;
    }
    if (gatedBySection != null && !sections.contains(gatedBySection)) return false;
    final requiredPermission = permission;
    if (requiredPermission != null && !can(user, requiredPermission)) return false;
    if (when != null && !when!(template)) return false;
    return true;
  }
}

class AppNavGroupData {
  const AppNavGroupData(this.group, this.entries, {String? titleKey, IconData? icon})
      : _titleKey = titleKey,
        _icon = icon;

  final AppNavGroup group;
  final List<AppNavEntry> entries;
  final String? _titleKey;
  final IconData? _icon;

  /// اسم المجموعة (اسم النشاط لو التصميم المخصص اداله اسم).
  String get titleKey => _titleKey ?? group.titleKey;
  String get descKey => '${titleKey}_desc';
  IconData get icon => _icon ?? group.icon;
}

/// كل عناصر القائمة بالمعرّف.
final Map<String, AppNavEntry> kAppNavEntriesById = <String, AppNavEntry>{
  for (final g in kAppNavGroups)
    for (final e in g.entries) e.id: e,
};

AppNavGroup _groupOf(String id) {
  for (final g in kAppNavGroups) {
    for (final e in g.entries) {
      if (e.id == id) return g.group;
    }
  }
  return AppNavGroup.tools;
}

/// ترتيب واضح للقائمة الجانبية: كل مجموعة بترتيب منطقي من الأهم للأقل،
/// وأيقونة مميزة لكل شاشة (مفيش تكرار بين الاختصارات).
final List<AppNavGroupData> kAppNavGroups = <AppNavGroupData>[
  AppNavGroupData(AppNavGroup.home, <AppNavEntry>[
    AppNavEntry.section(
      id: 'dashboard',
      titleKey: 'nav_dashboard',
      icon: Icons.dashboard_outlined,
      section: HomeSection.dashboard,
    ),
  ]),
  AppNavGroupData(AppNavGroup.sales, <AppNavEntry>[
    AppNavEntry.section(
      id: 'pos',
      titleKey: 'nav_pos',
      icon: Icons.point_of_sale_outlined,
      section: HomeSection.pos,
    ),
    AppNavEntry.section(
      id: 'tables',
      titleKey: 'nav_tables',
      icon: Icons.table_restaurant_outlined,
      section: HomeSection.tables,
    ),
    AppNavEntry.page(
      id: 'orders',
      titleKey: 'nav_orders',
      icon: Icons.receipt_long_outlined,
      permission: AppPermission.manageSales,
      gatedBySection: HomeSection.tables,
      builder: (_) => const OrdersScreen(),
    ),
    AppNavEntry.section(
      id: 'sales',
      titleKey: 'nav_sales',
      icon: Icons.receipt_outlined,
      section: HomeSection.sales,
    ),
    AppNavEntry.page(
      id: 'appointments',
      titleKey: 'nav_appointments',
      icon: Icons.event_available_outlined,
      permission: AppPermission.manageSales,
      when: (t) => t.usesAppointments,
      builder: (_) => const AppointmentsScreen(),
    ),
    AppNavEntry.page(
      id: 'work_orders',
      titleKey: 'nav_work_orders',
      icon: Icons.car_repair_outlined,
      permission: AppPermission.manageSales,
      when: (t) => t.usesWorkOrders,
      builder: (_) => const WorkOrdersScreen(),
    ),
    AppNavEntry.page(
      id: 'hotel_rooms',
      titleKey: 'nav_hotel_rooms',
      icon: Icons.hotel_outlined,
      permission: AppPermission.manageSales,
      when: (t) => t.usesRooms,
      builder: (_) => const HotelScreen(),
    ),
    AppNavEntry.page(
      id: 'online_store',
      titleKey: 'nav_online_store',
      icon: Icons.storefront_outlined,
      permission: AppPermission.manageSales,
      when: (t) => t.usesOnlineStore,
      builder: (_) => const OnlineStoreScreen(),
    ),
    AppNavEntry.page(
      id: 'daily_summary',
      titleKey: 'nav_daily_summary',
      icon: Icons.summarize_outlined,
      permission: AppPermission.manageSales,
      gatedBySection: HomeSection.pos,
      builder: (_) => const DailySummaryScreen(),
    ),
  ]),
  AppNavGroupData(AppNavGroup.inventory, <AppNavEntry>[
    AppNavEntry.section(
      id: 'products',
      titleKey: 'nav_products',
      icon: Icons.inventory_2_outlined,
      section: HomeSection.products,
    ),
    AppNavEntry.page(
      id: 'product_images',
      titleKey: 'nav_product_images',
      icon: Icons.image_outlined,
      permission: AppPermission.manageProducts,
      gatedBySection: HomeSection.products,
      builder: (_) => const ProductImagesScreen(),
    ),
    AppNavEntry.section(
      id: 'inventory',
      titleKey: 'nav_inventory',
      icon: Icons.swap_vert_circle_outlined,
      section: HomeSection.inventory,
    ),
    AppNavEntry.page(
      id: 'stocktake',
      titleKey: 'nav_stocktake',
      icon: Icons.qr_code_2,
      permission: AppPermission.manageInventory,
      gatedBySection: HomeSection.inventory,
      builder: (_) => const StocktakeScreen(),
    ),
    AppNavEntry.section(
      id: 'purchases',
      titleKey: 'nav_purchases',
      icon: Icons.local_shipping_outlined,
      section: HomeSection.purchases,
    ),
    AppNavEntry.page(
      id: 'supplier_docs',
      titleKey: 'nav_supplier_docs',
      icon: Icons.request_quote_outlined,
      permission: AppPermission.managePurchases,
      gatedBySection: HomeSection.purchases,
      builder: (_) => const SupplierDocsScreen(),
    ),
  ]),
  AppNavGroupData(AppNavGroup.customers, <AppNavEntry>[
    AppNavEntry.section(
      id: 'clients',
      titleKey: 'nav_clients',
      icon: Icons.people_alt_outlined,
      section: HomeSection.clients,
    ),
    AppNavEntry.section(
      id: 'clinic',
      titleKey: 'nav_clinic',
      icon: Icons.local_hospital_outlined,
      section: HomeSection.clinic,
    ),
    AppNavEntry.page(
      id: 'clinic_doctor',
      titleKey: 'nav_clinic_doctor',
      icon: Icons.medical_services_outlined,
      permission: AppPermission.viewMedical,
      gatedBySection: HomeSection.clinic,
      builder: (_) => const ClinicStationPage(station: 'doctor'),
    ),
    AppNavEntry.page(
      id: 'clinic_lab',
      titleKey: 'nav_clinic_lab',
      icon: Icons.biotech_outlined,
      permission: AppPermission.labWork,
      gatedBySection: HomeSection.clinic,
      builder: (_) => const ClinicStationPage(station: 'lab'),
    ),
    AppNavEntry.page(
      id: 'clinic_pharmacy',
      titleKey: 'nav_clinic_pharmacy',
      icon: Icons.medication_outlined,
      permission: AppPermission.dispenseMedicine,
      gatedBySection: HomeSection.clinic,
      builder: (_) => const ClinicStationPage(station: 'pharmacy'),
    ),
    AppNavEntry.page(
      id: 'patient_files',
      titleKey: 'nav_patient_files',
      icon: Icons.assignment_ind_outlined,
      permission: AppPermission.viewMedical,
      gatedBySection: HomeSection.clinic,
      builder: (_) => const PatientFilesScreen(),
    ),
    AppNavEntry.page(
      id: 'clinic_display',
      titleKey: 'nav_clinic_display',
      icon: Icons.airplay_outlined,
      permission: AppPermission.clinicQueue,
      gatedBySection: HomeSection.clinic,
      builder: (_) => const ClinicDisplayScreen(),
    ),
    AppNavEntry.page(
      id: 'clinic_reception',
      titleKey: 'nav_clinic_reception',
      icon: Icons.support_agent_outlined,
      permission: AppPermission.clinicQueue,
      gatedBySection: HomeSection.clinic,
      builder: (_) => const ClinicStationPage(station: 'reception'),
    ),
    AppNavEntry.page(
      id: 'clinic_patients',
      titleKey: 'nav_clinic_patients',
      icon: Icons.contact_page_outlined,
      permission: AppPermission.clinicQueue,
      gatedBySection: HomeSection.clinic,
      builder: (_) => const ClinicPatientsScreen(),
    ),
    AppNavEntry.page(
      id: 'clinic_doctors',
      titleKey: 'nav_clinic_doctors',
      icon: Icons.groups_2_outlined,
      permission: AppPermission.clinicQueue,
      gatedBySection: HomeSection.clinic,
      builder: (_) => const ClinicDoctorsScreen(),
    ),
    AppNavEntry.page(
      id: 'clinic_tests',
      titleKey: 'nav_clinic_tests',
      icon: Icons.science_outlined,
      permission: AppPermission.labWork,
      gatedBySection: HomeSection.clinic,
      builder: (_) => const ClinicTestsScreen(),
    ),
    AppNavEntry.page(
      id: 'clinic_medicines',
      titleKey: 'nav_clinic_medicines',
      icon: Icons.medication_liquid_outlined,
      permission: AppPermission.dispenseMedicine,
      gatedBySection: HomeSection.clinic,
      builder: (_) => const ClinicMedicinesScreen(),
    ),
    AppNavEntry.page(
      id: 'clinic_admissions',
      titleKey: 'nav_clinic_admissions',
      icon: Icons.bed_outlined,
      permission: AppPermission.clinicQueue,
      gatedBySection: HomeSection.clinic,
      builder: (_) => const ClinicAdmissionsScreen(),
    ),
    AppNavEntry.page(
      id: 'customer_groups',
      titleKey: 'nav_customer_groups',
      icon: Icons.local_offer_outlined,
      permission: AppPermission.manageSubscribers,
      gatedBySection: HomeSection.clients,
      builder: (_) => const CustomerGroupsScreen(),
    ),
    AppNavEntry.section(
      id: 'plans',
      titleKey: 'nav_plans',
      icon: Icons.card_membership_outlined,
      section: HomeSection.plans,
    ),
    AppNavEntry.section(
      id: 'loyalty',
      titleKey: 'nav_loyalty',
      icon: Icons.card_giftcard_outlined,
      section: HomeSection.loyalty,
    ),
    AppNavEntry.section(
      id: 'debts',
      titleKey: 'nav_debts',
      icon: Icons.account_balance_wallet_outlined,
      section: HomeSection.debts,
    ),
    AppNavEntry.page(
      id: 'cheques',
      titleKey: 'nav_cheques',
      icon: Icons.credit_score_outlined,
      permission: AppPermission.manageDebts,
      gatedBySection: HomeSection.debts,
      builder: (_) => const ChequesInstallmentsScreen(),
    ),
  ]),
  AppNavGroupData(AppNavGroup.kitchen, <AppNavEntry>[
    AppNavEntry.section(
      id: 'kitchen',
      titleKey: 'nav_kitchen',
      icon: Icons.soup_kitchen_outlined,
      section: HomeSection.kitchen,
    ),
    AppNavEntry.page(
      id: 'waiter',
      titleKey: 'nav_waiter',
      icon: Icons.room_service_outlined,
      permission: AppPermission.manageSales,
      gatedBySection: HomeSection.tables,
      builder: (_) => const WaiterModeScreen(),
    ),
    AppNavEntry.page(
      id: 'restaurant_delivery',
      titleKey: 'nav_restaurant_delivery',
      icon: Icons.delivery_dining_outlined,
      permission: AppPermission.manageSales,
      gatedBySection: HomeSection.kitchen,
      builder: (_) => const RestaurantDeliveryScreen(),
    ),
    AppNavEntry.page(
      id: 'restaurant_recipes',
      titleKey: 'nav_restaurant_recipes',
      icon: Icons.menu_book_outlined,
      permission: AppPermission.manageProducts,
      gatedBySection: HomeSection.kitchen,
      builder: (_) => const RestaurantRecipesScreen(),
    ),
    AppNavEntry.page(
      id: 'study_services',
      titleKey: 'nav_study_services',
      icon: Icons.local_cafe_outlined,
      permission: AppPermission.manageProducts,
      builder: (_) => const StudyServicesScreen(),
    ),
    AppNavEntry.page(
      id: 'kiosk',
      titleKey: 'nav_kiosk',
      icon: Icons.tablet_android_outlined,
      permission: AppPermission.manageSettings,
      gatedBySection: HomeSection.pos,
      builder: (_) => const KioskScreen(),
    ),
  ]),
  AppNavGroupData(AppNavGroup.people, <AppNavEntry>[
    AppNavEntry.section(
      id: 'employees',
      titleKey: 'nav_employees',
      icon: Icons.badge_outlined,
      section: HomeSection.employees,
    ),
    AppNavEntry.page(
      id: 'attendance',
      titleKey: 'nav_attendance',
      icon: Icons.fingerprint,
      permission: AppPermission.manageEmployees,
      gatedBySection: HomeSection.employees,
      builder: (_) => const AttendanceScreen(),
    ),
    AppNavEntry.page(
      id: 'shifts',
      titleKey: 'nav_shifts',
      icon: Icons.schedule_outlined,
      permission: AppPermission.manageEmployees,
      gatedBySection: HomeSection.employees,
      builder: (_) => const ShiftsScreen(),
    ),
    AppNavEntry.section(
      id: 'users',
      titleKey: 'nav_users',
      icon: Icons.manage_accounts_outlined,
      section: HomeSection.users,
    ),
    AppNavEntry.section(
      id: 'branches',
      titleKey: 'nav_branches',
      icon: Icons.store_mall_directory_outlined,
      section: HomeSection.branches,
    ),
  ]),
  AppNavGroupData(AppNavGroup.finance, <AppNavEntry>[
    AppNavEntry.page(
      id: 'accounting',
      titleKey: 'nav_accounting',
      icon: Icons.account_balance_outlined,
      permission: AppPermission.viewReports,
      gatedBySection: HomeSection.reports,
      builder: (_) => const AccountingScreen(),
    ),
    AppNavEntry.page(
      id: 'kpis',
      titleKey: 'nav_kpis',
      icon: Icons.monitor_heart_outlined,
      permission: AppPermission.viewReports,
      gatedBySection: HomeSection.reports,
      builder: (_) => const KpiDashboardScreen(),
    ),
    AppNavEntry.section(
      id: 'reports',
      titleKey: 'nav_reports',
      icon: Icons.insert_chart_outlined,
      section: HomeSection.reports,
    ),
    AppNavEntry.page(
      id: 'report_builder',
      titleKey: 'nav_report_builder',
      icon: Icons.table_chart_outlined,
      permission: AppPermission.viewReports,
      gatedBySection: HomeSection.reports,
      builder: (_) => const ReportBuilderScreen(),
    ),
    AppNavEntry.page(
      id: 'user_activity',
      titleKey: 'nav_user_activity',
      icon: Icons.history_edu_outlined,
      permission: AppPermission.viewAudit,
      gatedBySection: HomeSection.reports,
      builder: (_) => const UserActivityReportScreen(),
    ),
    AppNavEntry.section(
      id: 'audit',
      titleKey: 'nav_audit',
      icon: Icons.fact_check_outlined,
      section: HomeSection.audit,
    ),
    AppNavEntry.section(
      id: 'subscription',
      titleKey: 'nav_subscription',
      icon: Icons.workspace_premium_outlined,
      section: HomeSection.subscription,
    ),
  ]),
  AppNavGroupData(AppNavGroup.tools, <AppNavEntry>[
    AppNavEntry.section(
      id: 'tools',
      titleKey: 'nav_tools',
      icon: Icons.build_outlined,
      section: HomeSection.tools,
    ),
    AppNavEntry.page(
      id: 'erp_extras',
      titleKey: 'nav_erp_extras',
      icon: Icons.tune,
      permission: AppPermission.manageTools,
      gatedBySection: HomeSection.tools,
      builder: (_) => const ErpSettingsScreen(),
    ),
    AppNavEntry.page(
      id: 'notifications',
      titleKey: 'nav_notifications',
      icon: Icons.notifications_active_outlined,
      permission: AppPermission.manageSettings,
      builder: (_) => const NotificationsScreen(initialTab: 0),
    ),
    AppNavEntry.page(
      id: 'reminders',
      titleKey: 'nav_reminders',
      icon: Icons.alarm,
      permission: AppPermission.manageSettings,
      builder: (_) => const NotificationsScreen(initialTab: 1),
    ),
    AppNavEntry.section(
      id: 'backup',
      titleKey: 'nav_backup',
      icon: Icons.backup_outlined,
      section: HomeSection.backup,
    ),
    AppNavEntry.page(
      id: 'public_backup',
      titleKey: 'nav_public_backup',
      icon: Icons.folder_shared_outlined,
      permission: AppPermission.manageData,
      gatedBySection: HomeSection.backup,
      builder: (_) => const PublicBackupScreen(),
    ),
    AppNavEntry.page(
      id: 'tv',
      titleKey: 'nav_tv',
      icon: Icons.tv_outlined,
      permission: AppPermission.manageSettings,
      gatedBySection: HomeSection.reports,
      builder: (_) => const TvDashboardScreen(),
    ),
    AppNavEntry.page(
      id: 'study_cafe',
      titleKey: 'nav_study_cafe',
      icon: Icons.local_library_outlined,
      permission: AppPermission.manageSales,
      when: (template) => template.id == BusinessTemplate.studyCafe.id,
      builder: (_) => const StudyCafeHomeScreen(),
    ),
  ]),
  AppNavGroupData(AppNavGroup.settings, <AppNavEntry>[
    AppNavEntry.section(
      id: 'settings',
      titleKey: 'nav_settings',
      icon: Icons.settings_outlined,
      section: HomeSection.settings,
    ),
    AppNavEntry.section(
      id: 'data',
      titleKey: 'nav_data',
      icon: Icons.storage_outlined,
      section: HomeSection.data,
    ),
    AppNavEntry.page(
      id: 'server_connection',
      titleKey: 'nav_server_connection',
      icon: Icons.cloud_sync_outlined,
      permission: AppPermission.manageSettings,
      gatedBySection: HomeSection.settings,
      builder: (_) => const ServerConnectionScreen(),
    ),
    AppNavEntry.page(
      id: 'plan_license',
      titleKey: 'nav_plan_license',
      icon: Icons.verified_outlined,
      permission: AppPermission.manageSettings,
      gatedBySection: HomeSection.settings,
      builder: (_) => const PlanLicenseScreen(),
    ),
    AppNavEntry.page(
      id: 'license_alerts',
      titleKey: 'nav_license_alerts',
      icon: Icons.warning_amber_outlined,
      permission: AppPermission.manageSettings,
      gatedBySection: HomeSection.settings,
      builder: (_) => const LicenseAlertsScreen(),
    ),
    AppNavEntry.page(
      id: 'app_lock',
      titleKey: 'nav_app_lock',
      icon: Icons.lock_outline,
      permission: AppPermission.manageSettings,
      gatedBySection: HomeSection.settings,
      builder: (_) => const AppLockSettingsScreen(),
    ),
    AppNavEntry.page(
      id: 'about',
      titleKey: 'nav_about_app',
      icon: Icons.info_outline,
      permission: AppPermission.manageSettings,
      builder: (_) => const AboutAppScreen(),
    ),
    AppNavEntry.page(
      id: 'update',
      titleKey: 'nav_update_app',
      icon: Icons.system_update_alt,
      permission: AppPermission.manageSettings,
      builder: (_) => const UpdateScreen(),
    ),
  ]),
];

List<AppNavGroupData> visibleAppNavGroups(
  User? user,
  List<HomeSection> sections,
  BusinessTemplate template,
) {
  final result = <AppNavGroupData>[];
  final layout = activityLayoutFor(template.id);
  if (layout != null) {
    // النشاط ليه تطبيق مخصص: القائمة بترتيب النشاط وأسمائه، وأي حاجة مش فيه ما بتظهرش.
    for (final group in layout.groups) {
      final entries = <AppNavEntry>[
        for (final item in group.items)
          if (kAppNavEntriesById[item.id] case final entry?)
            if (entry.isVisible(user, sections, template)) entry.renamed(item.titleKey),
      ];
      if (entries.isNotEmpty) {
        result.add(AppNavGroupData(_groupOf(group.items.first.id), entries, titleKey: group.titleKey, icon: group.icon));
      }
    }
    return result;
  }
  for (final group in kAppNavGroups) {
    final entries = group.entries
        .where((entry) => entry.isVisible(user, sections, template))
        .toList();
    if (entries.isNotEmpty) {
      result.add(AppNavGroupData(group.group, entries));
    }
  }
  return result;
}

const Set<HomeSection> _saasSections = <HomeSection>{
  HomeSection.kitchen,
  HomeSection.purchases,
  HomeSection.loyalty,
  HomeSection.audit,
  HomeSection.subscription,
  HomeSection.backup,
};

/// اسم العنصر: أقسام النشاط تاخد مصطلح النشاط، والمزايا الإضافية تاخد الترجمة المباشرة.
String appNavEntryLabel(
  AppNavEntry entry,
  AppSettingsState settings,
  AppStrings strings,
) {
  final override = entry.titleOverride;
  if (override != null) return strings.t(override);
  if (entry.section != null) {
    if (_saasSections.contains(entry.section)) {
      return saasText(strings, entry.titleKey);
    }
    return settings.term(strings, entry.titleKey);
  }
  return strings.t(entry.titleKey);
}
