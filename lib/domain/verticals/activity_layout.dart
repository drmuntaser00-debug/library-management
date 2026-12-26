import 'package:flutter/material.dart';

import '../../navigation/home_section.dart';
import 'app_module.dart';
import 'business_template.dart';

/// عنصر في قائمة النشاط: معرّف شاشة موجودة في التطبيق، واسمها في النشاط ده.
class ActivityNavItem {
  const ActivityNavItem(this.id, [this.titleKey]);

  /// معرّف عنصر القائمة (قسم أو شاشة).
  final String id;

  /// اسم الشاشة في النشاط ده (مفتاح نص). null = الاسم العادي.
  final String? titleKey;
}

/// مجموعة في قائمة النشاط (زي «الاستقبال» أو «المطبخ»).
class ActivityNavGroup {
  const ActivityNavGroup({required this.titleKey, required this.icon, required this.items});

  final String titleKey;
  final IconData icon;
  final List<ActivityNavItem> items;

  String get descKey => '${titleKey}_desc';
}

/// تصميم التطبيق لنشاط معيّن: القائمة كلها مبنية للنشاط ده بس، وأي شاشة
/// مش مذكورة هنا ما بتظهرش (مثلًا المطبخ ما بيظهرش في العيادة).
class ActivityLayout {
  const ActivityLayout({required this.appTitleKey, required this.groups, this.extraSections = const <HomeSection>{}});

  /// اسم التطبيق للنشاط (زي «نظام إدارة العيادة»).
  final String appTitleKey;
  final List<ActivityNavGroup> groups;

  /// أقسام مسموحة ومش ظاهرة في القائمة (بتتفتح من جوه شاشات تانية).
  final Set<HomeSection> extraSections;

  Set<String> get itemIds => <String>{for (final g in groups) for (final i in g.items) i.id};

  /// الأقسام اللي النشاط بيستخدمها (الباقي مقفول).
  Set<HomeSection> get sections => <HomeSection>{
        for (final s in HomeSection.values)
          if (itemIds.contains(s.name)) s,
        ...extraSections,
      };
}

/// الأنشطة اللي ليها تطبيق مصمم ليها بالكامل. باقي الأنشطة بتفضل بالقائمة العامة.
const Map<String, ActivityLayout> kActivityLayouts = <String, ActivityLayout>{
  'clinic': ActivityLayout(
    appTitleKey: 'act_clinic_app',
    groups: <ActivityNavGroup>[
      ActivityNavGroup(titleKey: 'act_g_home', icon: Icons.dashboard_outlined, items: <ActivityNavItem>[
        ActivityNavItem('dashboard', 'act_clinic_dashboard'),
        ActivityNavItem('clinic', 'act_clinic_queue'),
      ]),
      ActivityNavGroup(titleKey: 'act_g_reception', icon: Icons.support_agent_outlined, items: <ActivityNavItem>[
        ActivityNavItem('clinic_reception', 'act_clinic_reception'),
        ActivityNavItem('clinic_patients', 'act_clinic_patients'),
        ActivityNavItem('appointments', 'act_clinic_appointments'),
        ActivityNavItem('clinic_display', 'act_clinic_display'),
      ]),
      ActivityNavGroup(titleKey: 'act_g_doctors', icon: Icons.medical_services_outlined, items: <ActivityNavItem>[
        ActivityNavItem('clinic_doctor', 'act_clinic_doctor_room'),
        ActivityNavItem('clinic_doctors', 'act_clinic_doctors'),
        ActivityNavItem('patient_files', 'act_clinic_files'),
      ]),
      ActivityNavGroup(titleKey: 'act_g_lab', icon: Icons.biotech_outlined, items: <ActivityNavItem>[
        ActivityNavItem('clinic_lab', 'act_clinic_lab_queue'),
        ActivityNavItem('clinic_tests', 'act_clinic_tests'),
      ]),
      ActivityNavGroup(titleKey: 'act_g_pharmacy', icon: Icons.medication_outlined, items: <ActivityNavItem>[
        ActivityNavItem('clinic_pharmacy', 'act_clinic_dispense'),
        ActivityNavItem('clinic_medicines', 'act_clinic_medicines'),
        ActivityNavItem('pos', 'act_clinic_pharmacy_sale'),
        ActivityNavItem('inventory', 'act_clinic_stock'),
        ActivityNavItem('purchases', 'act_clinic_purchases'),
      ]),
      ActivityNavGroup(titleKey: 'act_g_admission', icon: Icons.bed_outlined, items: <ActivityNavItem>[
        ActivityNavItem('clinic_admissions', 'act_clinic_admissions'),
      ]),
      ActivityNavGroup(titleKey: 'act_g_accounts', icon: Icons.account_balance_wallet_outlined, items: <ActivityNavItem>[
        ActivityNavItem('sales', 'act_clinic_invoices'),
        ActivityNavItem('daily_summary'),
        ActivityNavItem('debts', 'act_clinic_patient_accounts'),
        ActivityNavItem('accounting'),
        ActivityNavItem('reports'),
        ActivityNavItem('kpis'),
      ]),
      ActivityNavGroup(titleKey: 'act_g_staff', icon: Icons.badge_outlined, items: <ActivityNavItem>[
        ActivityNavItem('employees'),
        ActivityNavItem('attendance'),
        ActivityNavItem('shifts'),
        ActivityNavItem('branches'),
      ]),
      ActivityNavGroup(titleKey: 'act_g_settings', icon: Icons.settings_outlined, items: _settingsItems),
    ],
  ),
  'restaurant': ActivityLayout(
    appTitleKey: 'act_restaurant_app',
    groups: <ActivityNavGroup>[
      ActivityNavGroup(titleKey: 'act_g_home', icon: Icons.dashboard_outlined, items: <ActivityNavItem>[
        ActivityNavItem('dashboard', 'act_restaurant_dashboard'),
      ]),
      ActivityNavGroup(titleKey: 'act_g_orders', icon: Icons.receipt_long_outlined, items: <ActivityNavItem>[
        ActivityNavItem('pos', 'act_restaurant_new_order'),
        ActivityNavItem('tables'),
        ActivityNavItem('orders', 'act_restaurant_live_orders'),
        ActivityNavItem('restaurant_delivery', 'act_restaurant_delivery'),
        ActivityNavItem('waiter'),
        ActivityNavItem('kiosk', 'act_restaurant_kiosk'),
        ActivityNavItem('sales', 'act_restaurant_history'),
        ActivityNavItem('daily_summary'),
      ]),
      ActivityNavGroup(titleKey: 'act_g_kitchen', icon: Icons.soup_kitchen_outlined, items: <ActivityNavItem>[
        ActivityNavItem('kitchen', 'act_restaurant_kitchen'),
        ActivityNavItem('restaurant_recipes', 'act_restaurant_recipes'),
      ]),
      ActivityNavGroup(titleKey: 'act_g_menu', icon: Icons.restaurant_menu_outlined, items: <ActivityNavItem>[
        ActivityNavItem('products', 'act_restaurant_menu'),
        ActivityNavItem('product_images', 'act_restaurant_menu_photos'),
        ActivityNavItem('online_store', 'act_restaurant_online_menu'),
        ActivityNavItem('inventory', 'act_restaurant_stock'),
        ActivityNavItem('stocktake'),
        ActivityNavItem('purchases'),
      ]),
      ActivityNavGroup(titleKey: 'act_g_customers', icon: Icons.people_alt_outlined, items: <ActivityNavItem>[
        ActivityNavItem('clients'),
        ActivityNavItem('loyalty'),
        ActivityNavItem('debts'),
      ]),
      ActivityNavGroup(titleKey: 'act_g_accounts', icon: Icons.account_balance_wallet_outlined, items: <ActivityNavItem>[
        ActivityNavItem('accounting'),
        ActivityNavItem('reports'),
        ActivityNavItem('kpis'),
      ]),
      ActivityNavGroup(titleKey: 'act_g_staff', icon: Icons.badge_outlined, items: <ActivityNavItem>[
        ActivityNavItem('employees'),
        ActivityNavItem('attendance'),
        ActivityNavItem('shifts'),
        ActivityNavItem('branches'),
      ]),
      ActivityNavGroup(titleKey: 'act_g_settings', icon: Icons.settings_outlined, items: _settingsItems),
    ],
  ),
  'study_cafe': ActivityLayout(
    appTitleKey: 'act_study_app',
    groups: <ActivityNavGroup>[
      ActivityNavGroup(titleKey: 'act_g_home', icon: Icons.dashboard_outlined, items: <ActivityNavItem>[
        ActivityNavItem('dashboard', 'act_study_dashboard'),
      ]),
      ActivityNavGroup(titleKey: 'act_g_hall', icon: Icons.event_seat_outlined, items: <ActivityNavItem>[
        ActivityNavItem('study_cafe', 'act_study_hall'),
        ActivityNavItem('kiosk', 'act_study_kiosk'),
      ]),
      ActivityNavGroup(titleKey: 'act_g_students', icon: Icons.school_outlined, items: <ActivityNavItem>[
        ActivityNavItem('clients', 'act_study_students'),
        ActivityNavItem('plans', 'act_study_plans'),
        ActivityNavItem('debts', 'act_study_accounts'),
      ]),
      ActivityNavGroup(titleKey: 'act_g_services', icon: Icons.local_cafe_outlined, items: <ActivityNavItem>[
        ActivityNavItem('pos', 'act_study_buffet'),
        ActivityNavItem('kitchen', 'act_study_kitchen'),
        ActivityNavItem('study_services', 'act_study_services'),
        ActivityNavItem('products', 'act_study_items'),
        ActivityNavItem('inventory'),
        ActivityNavItem('purchases'),
      ]),
      ActivityNavGroup(titleKey: 'act_g_accounts', icon: Icons.account_balance_wallet_outlined, items: <ActivityNavItem>[
        ActivityNavItem('sales'),
        ActivityNavItem('daily_summary'),
        ActivityNavItem('accounting'),
        ActivityNavItem('reports'),
        ActivityNavItem('kpis'),
      ]),
      ActivityNavGroup(titleKey: 'act_g_staff', icon: Icons.badge_outlined, items: <ActivityNavItem>[
        ActivityNavItem('employees'),
        ActivityNavItem('attendance'),
        ActivityNavItem('shifts'),
        ActivityNavItem('branches'),
      ]),
      ActivityNavGroup(titleKey: 'act_g_settings', icon: Icons.settings_outlined, items: _settingsItems),
    ],
  ),
};

const List<ActivityNavItem> _settingsItems = <ActivityNavItem>[
  ActivityNavItem('settings'),
  ActivityNavItem('users'),
  ActivityNavItem('server_connection'),
  ActivityNavItem('notifications'),
  ActivityNavItem('reminders'),
  ActivityNavItem('backup'),
  ActivityNavItem('data'),
  ActivityNavItem('user_activity'),
  ActivityNavItem('audit'),
  ActivityNavItem('plan_license'),
  ActivityNavItem('subscription'),
  ActivityNavItem('app_lock'),
  ActivityNavItem('update'),
  ActivityNavItem('about'),
];

/// تصميم النشاط لو ليه تطبيق مخصص، وإلا null.
ActivityLayout? activityLayoutFor(String? businessId) => kActivityLayouts[businessId];

/// اسم التطبيق اللي بيظهر في العنوان وشاشة الدخول حسب النشاط.
String activityAppTitleKey(String businessId) => activityLayoutFor(businessId)?.appTitleKey ?? 'app_name';

/// فواتير الكاشير بتروح للمطبخ كطلبات؟ (المطعم والبوفيه أيوه، العيادة لأ).
bool sendsToKitchen(BusinessTemplate template) {
  final layout = activityLayoutFor(template.id);
  if (layout != null) return layout.sections.contains(HomeSection.kitchen);
  return modulesForTemplate(template)[AppModule.kitchen] == true;
}
