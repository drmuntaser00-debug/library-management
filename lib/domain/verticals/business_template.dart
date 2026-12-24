import 'package:flutter/material.dart';

import 'app_module.dart';

/// قالب نوع النشاط: يحدد المصطلحات والأقسام والتصنيفات الافتراضية.
class BusinessTemplate {
  const BusinessTemplate({
    required this.id,
    required this.labelAr,
    required this.labelEn,
    required this.descriptionAr,
    required this.descriptionEn,
    required this.icon,
    required this.termOverrides,
    required this.sampleCategories,
    required this.defaultUnit,
    this.tracksExpiry = false,
    this.tracksTables = false,
  });

  final String id;
  final String labelAr;
  final String labelEn;
  final String labelEn2 = '';
  final String descriptionAr;
  final String descriptionEn;
  final IconData icon;
  final Map<String, String> termOverrides;
  final List<String> sampleCategories;
  final String defaultUnit;
  final bool tracksExpiry;
  final bool tracksTables;

  String label(String languageCode) => languageCode == 'en' ? labelEn : labelAr;
  String description(String languageCode) =>
      languageCode == 'en' ? descriptionEn : descriptionAr;

  static const BusinessTemplate library = BusinessTemplate(
    id: 'library',
    labelAr: 'مكتبة',
    labelEn: 'Library',
    descriptionAr: 'مشتركون واشتراكات، كتب وقرطاسية، ديون.',
    descriptionEn: 'Subscriptions, books and stationery, debts.',
    icon: Icons.menu_book_outlined,
    termOverrides: <String, String>{},
    sampleCategories: <String>['روايات', 'كتب دراسية', 'قرطاسية', 'ألعاب تعليمية'],
    defaultUnit: 'قطعة',
  );

  static const BusinessTemplate pharmacy = BusinessTemplate(
    id: 'pharmacy',
    labelAr: 'صيدلية',
    labelEn: 'Pharmacy',
    descriptionAr: 'أدوية ومستلزمات طبية مع تتبع الصلاحية والتشغيلة.',
    descriptionEn: 'Medicines and supplies with expiry/batch tracking.',
    icon: Icons.medication_outlined,
    termOverrides: <String, String>{
      'nav_clients': 'العملاء',
      'nav_products': 'الأدوية والأصناف',
      'nav_pos': 'بيع دواء',
      'nav_debts': 'حسابات العملاء',
      'nav_inventory': 'حركة المخزون',
      'kpi_products': 'الأصناف',
      'kpi_low_stock': 'أصناف منخفضة',
      'kpi_out_of_stock': 'أصناف نافذة',
      'add_product': 'إضافة صنف',
      'product_name': 'اسم الدواء / الصنف',
      'pos_cart': 'فاتورة البيع',
    },
    sampleCategories: <String>['أدوية', 'مستلزمات طبية', 'عناية شخصية', 'فيتامينات'],
    defaultUnit: 'علبة',
    tracksExpiry: true,
  );

  static const BusinessTemplate supermarket = BusinessTemplate(
    id: 'supermarket',
    labelAr: 'سوبرماركت',
    labelEn: 'Supermarket',
    descriptionAr: 'سلع بالوزن والقطعة، كاشير سريع، عروض وتقارير.',
    descriptionEn: 'Weighted and unit goods, fast cashier, reports.',
    icon: Icons.shopping_cart_checkout_outlined,
    termOverrides: <String, String>{
      'nav_clients': 'العملاء',
      'nav_products': 'السلع',
      'nav_pos': 'الكاشير',
      'nav_debts': 'الحسابات الآجلة',
      'kpi_products': 'عدد السلع',
      'add_product': 'إضافة سلعة',
      'product_name': 'اسم السلعة',
      'pos_cart': 'سلة المشتريات',
    },
    sampleCategories: <String>['بقالة', 'مشروبات', 'منظفات', 'مجمدات'],
    defaultUnit: 'قطعة',
  );

  static const BusinessTemplate restaurant = BusinessTemplate(
    id: 'restaurant',
    labelAr: 'مطعم / كافيه',
    labelEn: 'Restaurant / Cafe',
    descriptionAr: 'وجبات وطلبات، طاولات وحسابات والمزيد.',
    descriptionEn: 'Meals and orders, tables and tabs and more.',
    icon: Icons.restaurant_menu_outlined,
    termOverrides: <String, String>{
      'nav_clients': 'العملاء',
      'nav_products': 'الوجبات',
      'nav_pos': 'الطلبات',
      'nav_debts': 'حسابات العملاء',
      'nav_sales': 'سجل الطلبات',
      'nav_tables': 'الطاولات',
      'kpi_products': 'عدد الأصناف',
      'kpi_sales_count': 'عدد الطلبات',
      'add_product': 'إضافة صنف',
      'product_name': 'اسم الوجبة / الصنف',
      'pos_cart': 'الطلب',
      'pos_complete_sale': 'إتمام الطلب',
      'pos_new_sale': 'طلب جديد',
      'pos_receipt_title': 'فاتورة الطلب',
      'invoice_number': 'رقم الطلب',
      'sale_date': 'وقت الطلب',
      'kpi_today_sales': 'طلبات اليوم',
      'kpi_month_sales': 'طلبات الشهر',
      'recent_sales_title': 'أحدث الطلبات',
    },
    sampleCategories: <String>['مقبلات', 'أطباق رئيسية', 'مشروبات', 'حلويات'],
    defaultUnit: 'طلب',
    tracksTables: true,
  );

  static const BusinessTemplate retail = BusinessTemplate(
    id: 'retail',
    labelAr: 'تجارة تجزئة',
    labelEn: 'Retail',
    descriptionAr: 'منتجات عامة وكاشير وإدارة مخزون.',
    descriptionEn: 'General products, cashier and inventory.',
    icon: Icons.storefront_outlined,
    termOverrides: <String, String>{
      'nav_clients': 'العملاء',
      'nav_products': 'المنتجات',
      'nav_pos': 'الكاشير',
      'nav_debts': 'الحسابات الآجلة',
      'pos_cart': 'سلة المشتريات',
    },
    sampleCategories: <String>['ملابس', 'إكسسوارات', 'إلكترونيات', 'منزلية'],
    defaultUnit: 'قطعة',
  );

  static const BusinessTemplate gym = BusinessTemplate(
    id: 'gym',
    labelAr: 'جيم / صالة رياضية',
    labelEn: 'Gym / Fitness',
    descriptionAr: 'أعضاء واشتراكات شهرية وسنوية، مدربين، مبيعات ومستلزمات.',
    descriptionEn: 'Members and memberships, coaches, sales and supplies.',
    icon: Icons.fitness_center_outlined,
    termOverrides: <String, String>{
      'nav_clients': 'الأعضاء',
      'nav_pos': 'بيع اشتراك / صنف',
      'nav_products': 'الخدمات والمستلزمات',
      'nav_debts': 'حسابات الأعضاء',
      'kpi_products': 'عدد الخدمات والأصناف',
      'kpi_subscribers': 'الأعضاء',
      'add_product': 'إضافة خدمة / صنف',
      'product_name': 'اسم الخدمة / الصنف',
      'pos_cart': 'السلة',
      'pos_receipt_title': 'فاتورة الاشتراك / البيع',
      'recent_sales_title': 'أحدث المبيعات والاشتراكات',
    },
    sampleCategories: <String>['اشتراكات شهرية', 'اشتراكات سنوية', 'تدريب شخصي', 'مكملات'],
    defaultUnit: 'اشتراك',
  );

  static const BusinessTemplate studyCafe = BusinessTemplate(
    id: 'study_cafe',
    labelAr: 'مكتبة مذاكرة / كافيه دراسة',
    labelEn: 'Study Café',
    descriptionAr: 'كراسي وزيارات بالساعة، اشتراكات، بوفيه بتاب مفتوح، كاميرات وتقارير.',
    descriptionEn: 'Seats, hourly visits, memberships, buffet tabs, cameras and reports.',
    icon: Icons.local_library_outlined,
    termOverrides: <String, String>{
      'nav_clients': 'المشتركون',
      'nav_products': 'البوفيه والأصناف',
      'nav_pos': 'الكاشير / الطلبات',
      'nav_debts': 'حسابات المشتركين',
      'nav_sales': 'سجل المبيعات',
      'kpi_products': 'عدد أصناف البوفيه',
      'kpi_subscribers': 'المشتركون',
      'add_product': 'إضافة صنف',
      'product_name': 'اسم الصنف',
      'pos_cart': 'الطلب',
      'pos_complete_sale': 'إتمام الطلب',
      'pos_new_sale': 'طلب جديد',
      'pos_receipt_title': 'فاتورة الطلب',
      'recent_sales_title': 'أحدث المبيعات',
    },
    sampleCategories: <String>['مشروبات ساخنة', 'مشروبات باردة', 'ساندوتشات', 'حلويات', 'قرطاسية'],
    defaultUnit: 'قطعة',
  );

  static const List<BusinessTemplate> all = <BusinessTemplate>[
    library,
    pharmacy,
    supermarket,
    restaurant,
    retail,
    gym,
    studyCafe,
  ];

  static BusinessTemplate byId(String? id) {
    for (final t in all) {
      if (t.id == id) return t;
    }
    return library;
  }
}

/// أقسام متاحة لكل نشاط.
Map<AppModule, bool> modulesForTemplate(BusinessTemplate template) {
  const allOn = <AppModule, bool>{
    AppModule.dashboard: true,
    AppModule.clients: true,
    AppModule.pos: true,
    AppModule.products: true,
    AppModule.debts: true,
    AppModule.employees: true,
    AppModule.reports: true,
    AppModule.plans: true,
    AppModule.users: true,
    AppModule.branches: true,
    AppModule.inventory: true,
    AppModule.sales: true,
    AppModule.tables: true,
    AppModule.tools: true,
    AppModule.settings: true,
    AppModule.data: true,
    AppModule.kitchen: false,
    AppModule.purchases: true,
    AppModule.loyalty: true,
    AppModule.audit: true,
    AppModule.subscription: true,
    AppModule.backup: true,
  };
  final map = Map<AppModule, bool>.from(allOn);
  if (template.id == BusinessTemplate.restaurant.id) {
    map[AppModule.plans] = false;
    map[AppModule.tables] = true;
    map[AppModule.kitchen] = true;
  }
  if (template.id == BusinessTemplate.supermarket.id) {
    map[AppModule.plans] = false;
  }
  if (template.id == BusinessTemplate.gym.id) {
    map[AppModule.tables] = false;
    map[AppModule.kitchen] = false;
    map[AppModule.purchases] = false;
    map[AppModule.plans] = true;
  }
  if (template.id == BusinessTemplate.studyCafe.id) {
    map[AppModule.kitchen] = false;
    map[AppModule.tables] = false;
  }
  if (template.id == BusinessTemplate.pharmacy.id) {
    map[AppModule.kitchen] = false;
    map[AppModule.tables] = false;
  }
  return map;
}
