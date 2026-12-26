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
    this.termOverridesEn = const <String, String>{},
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

  /// نفس المصطلحات بالإنجليزية (لما التطبيق يكون بالإنجليزي).
  final Map<String, String> termOverridesEn;
  final List<String> sampleCategories;
  final String defaultUnit;
  final bool tracksExpiry;
  final bool tracksTables;

  /// الأنشطة اللي شغلها بالمواعيد والحجز.
  static const Set<String> appointmentBusinesses = <String>{'salon', 'clinic', 'services', 'training', 'gym'};
  bool get usesAppointments => appointmentBusinesses.contains(id);
  bool get usesWorkOrders => id == 'auto_workshop';
  bool get usesRooms => id == 'hotel';

  /// الأنشطة اللي ممكن يكون ليها متجر أونلاين بأصنافها.
  static const Set<String> onlineStoreBusinesses = <String>{
    'online_store', 'retail', 'fashion', 'electronics', 'supermarket', 'pharmacy',
    'bakery', 'restaurant', 'library', 'wholesale',
  };
  bool get usesOnlineStore => onlineStoreBusinesses.contains(id);

  String label(String languageCode) => languageCode == 'en' ? labelEn : labelAr;

  /// الوحدة الافتراضية للأصناف حسب اللغة.
  String unitFor(String languageCode) => languageCode == 'en' ? (_unitsEn[defaultUnit] ?? defaultUnit) : defaultUnit;

  static const Map<String, String> _unitsEn = <String, String>{
    'قطعة': 'piece',
    'علبة': 'box',
    'طلب': 'order',
    'اشتراك': 'membership',
    'خدمة': 'service',
    'كرتونة': 'carton',
  };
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
    termOverridesEn: <String, String>{
      'nav_clients': 'Customers',
      'nav_products': 'Medicines and items',
      'nav_pos': 'Sell medicine',
      'nav_debts': 'Customer accounts',
      'nav_inventory': 'Stock movements',
      'kpi_products': 'Items',
      'kpi_low_stock': 'Low stock items',
      'kpi_out_of_stock': 'Out of stock items',
      'add_product': 'Add item',
      'product_name': 'Medicine / item name',
      'pos_cart': 'Sales invoice',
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
    termOverridesEn: <String, String>{
      'nav_clients': 'Customers',
      'nav_products': 'Goods',
      'nav_pos': 'Cashier',
      'nav_debts': 'Credit accounts',
      'kpi_products': 'Number of goods',
      'add_product': 'Add goods',
      'product_name': 'Goods name',
      'pos_cart': 'Shopping cart',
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
      'pos_customer': 'العميل (اختياري)',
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
    termOverridesEn: <String, String>{
      'pos_customer': 'Customer (optional)',
      'nav_clients': 'Customers',
      'nav_products': 'Meals',
      'nav_pos': 'Orders',
      'nav_debts': 'Customer accounts',
      'nav_sales': 'Order history',
      'nav_tables': 'Tables',
      'kpi_products': 'Number of items',
      'kpi_sales_count': 'Number of orders',
      'add_product': 'Add item',
      'product_name': 'Meal / item name',
      'pos_cart': 'Order',
      'pos_complete_sale': 'Complete order',
      'pos_new_sale': 'New order',
      'pos_receipt_title': 'Order receipt',
      'invoice_number': 'Order number',
      'sale_date': 'Order time',
      'kpi_today_sales': 'Today\'s orders',
      'kpi_month_sales': 'This month\'s orders',
      'recent_sales_title': 'Latest orders',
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
    termOverridesEn: <String, String>{
      'nav_clients': 'Customers',
      'nav_products': 'Products',
      'nav_pos': 'Cashier',
      'nav_debts': 'Credit accounts',
      'pos_cart': 'Shopping cart',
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
    termOverridesEn: <String, String>{
      'nav_clients': 'Members',
      'nav_pos': 'Sell membership / item',
      'nav_products': 'Services and supplies',
      'nav_debts': 'Member accounts',
      'kpi_products': 'Number of services and items',
      'kpi_subscribers': 'Members',
      'add_product': 'Add service / item',
      'product_name': 'Service / item name',
      'pos_cart': 'Cart',
      'pos_receipt_title': 'Membership / sale receipt',
      'recent_sales_title': 'Latest sales and memberships',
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
      'pos_customer': 'الطالب (اختياري)',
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
    termOverridesEn: <String, String>{
      'pos_customer': 'Student (optional)',
      'nav_clients': 'Members',
      'nav_products': 'Buffet and items',
      'nav_pos': 'Cashier / orders',
      'nav_debts': 'Member accounts',
      'nav_sales': 'Sales history',
      'kpi_products': 'Buffet items',
      'kpi_subscribers': 'Members',
      'add_product': 'Add item',
      'product_name': 'Item name',
      'pos_cart': 'Order',
      'pos_complete_sale': 'Complete order',
      'pos_new_sale': 'New order',
      'pos_receipt_title': 'Order receipt',
      'recent_sales_title': 'Latest sales',
    },
    sampleCategories: <String>['مشروبات ساخنة', 'مشروبات باردة', 'ساندوتشات', 'حلويات', 'قرطاسية'],
    defaultUnit: 'قطعة',
  );


  static const BusinessTemplate fashion = BusinessTemplate(
    id: 'fashion',
    labelAr: 'ملابس وأحذية',
    labelEn: 'Fashion & shoes',
    descriptionAr: 'ملابس وأحذية وإكسسوارات، كاشير، مخزون الفروع، عروض وولاء.',
    descriptionEn: 'Clothes, shoes and accessories, cashier, branch stock, offers and loyalty.',
    icon: Icons.checkroom_outlined,
    termOverrides: <String, String>{
      'nav_clients': 'العملاء',
      'nav_products': 'الموديلات والأصناف',
      'nav_pos': 'الكاشير',
      'nav_debts': 'الحسابات الآجلة',
      'add_product': 'إضافة موديل',
      'product_name': 'اسم الموديل / الصنف',
      'pos_cart': 'سلة المشتريات',
    },
    termOverridesEn: <String, String>{
      'nav_clients': 'Customers',
      'nav_products': 'Styles and items',
      'nav_pos': 'Cashier',
      'nav_debts': 'Credit accounts',
      'add_product': 'Add style',
      'product_name': 'Style / item name',
      'pos_cart': 'Shopping cart',
    },
    sampleCategories: <String>['رجالي', 'حريمي', 'أطفال', 'أحذية', 'إكسسوارات'],
    defaultUnit: 'قطعة',
  );

  static const BusinessTemplate electronics = BusinessTemplate(
    id: 'electronics',
    labelAr: 'موبايلات وإلكترونيات',
    labelEn: 'Mobiles & electronics',
    descriptionAr: 'أجهزة وإكسسوارات وقطع غيار، أقساط وشيكات، مشتريات من الموردين.',
    descriptionEn: 'Devices, accessories and spare parts, instalments, supplier purchases.',
    icon: Icons.smartphone_outlined,
    termOverrides: <String, String>{
      'nav_clients': 'العملاء',
      'nav_products': 'الأجهزة والأصناف',
      'nav_pos': 'الكاشير',
      'nav_debts': 'الأقساط والآجل',
      'add_product': 'إضافة جهاز / صنف',
      'product_name': 'اسم الجهاز / الصنف',
      'pos_cart': 'الفاتورة',
    },
    termOverridesEn: <String, String>{
      'nav_clients': 'Customers',
      'nav_products': 'Devices and items',
      'nav_pos': 'Cashier',
      'nav_debts': 'Installments and credit',
      'add_product': 'Add device / item',
      'product_name': 'Device / item name',
      'pos_cart': 'Invoice',
    },
    sampleCategories: <String>['موبايلات', 'إكسسوارات', 'قطع غيار', 'كمبيوتر', 'صيانة'],
    defaultUnit: 'قطعة',
  );

  static const BusinessTemplate bakery = BusinessTemplate(
    id: 'bakery',
    labelAr: 'مخبز وحلويات',
    labelEn: 'Bakery & sweets',
    descriptionAr: 'مخبوزات وحلويات بالقطعة والوزن، طلبات للمطبخ، صلاحية يومية.',
    descriptionEn: 'Baked goods and sweets by piece or weight, kitchen orders, daily expiry.',
    icon: Icons.bakery_dining_outlined,
    termOverrides: <String, String>{
      'nav_clients': 'العملاء',
      'nav_products': 'المخبوزات والحلويات',
      'nav_pos': 'الكاشير',
      'nav_debts': 'الحسابات الآجلة',
      'add_product': 'إضافة صنف',
      'product_name': 'اسم الصنف',
      'pos_cart': 'الطلب',
      'pos_new_sale': 'طلب جديد',
    },
    termOverridesEn: <String, String>{
      'nav_clients': 'Customers',
      'nav_products': 'Baked goods and sweets',
      'nav_pos': 'Cashier',
      'nav_debts': 'Credit accounts',
      'add_product': 'Add item',
      'product_name': 'Item name',
      'pos_cart': 'Order',
      'pos_new_sale': 'New order',
    },
    sampleCategories: <String>['خبز', 'معجنات', 'تورت', 'حلويات شرقية', 'مشروبات'],
    defaultUnit: 'قطعة',
    tracksExpiry: true,
  );

  static const BusinessTemplate salon = BusinessTemplate(
    id: 'salon',
    labelAr: 'صالون وتجميل',
    labelEn: 'Salon & beauty',
    descriptionAr: 'خدمات وباقات، عميلات وعضويات، منتجات تجميل، عمولة الموظفين.',
    descriptionEn: 'Services and packages, client memberships, beauty products, staff.',
    icon: Icons.content_cut_outlined,
    termOverrides: <String, String>{
      'nav_clients': 'العملاء',
      'nav_products': 'الخدمات والمنتجات',
      'nav_pos': 'تسجيل خدمة / بيع',
      'nav_debts': 'حسابات العملاء',
      'nav_plans': 'الباقات',
      'add_product': 'إضافة خدمة / منتج',
      'product_name': 'اسم الخدمة / المنتج',
      'pos_cart': 'الفاتورة',
    },
    termOverridesEn: <String, String>{
      'nav_clients': 'Clients',
      'nav_products': 'Services and products',
      'nav_pos': 'Record service / sale',
      'nav_debts': 'Client accounts',
      'nav_plans': 'Packages',
      'add_product': 'Add service / product',
      'product_name': 'Service / product name',
      'pos_cart': 'Invoice',
    },
    sampleCategories: <String>['شعر', 'بشرة', 'أظافر', 'مكياج', 'منتجات'],
    defaultUnit: 'خدمة',
  );

  static const BusinessTemplate clinic = BusinessTemplate(
    id: 'clinic',
    labelAr: 'عيادة / مركز طبي',
    labelEn: 'Clinic / medical center',
    descriptionAr: 'مواعيد وكشوفات، ملفات المرضى، خدمات وأدوية، حسابات المرضى.',
    descriptionEn: 'Appointments and visits, patient files, services and medicines, patient accounts.',
    icon: Icons.local_hospital_outlined,
    termOverrides: <String, String>{
      'pos_customer': 'المريض (اختياري)',
      'nav_clients': 'المرضى',
      'nav_products': 'الخدمات والأصناف',
      'nav_pos': 'تسجيل كشف / بيع',
      'nav_debts': 'حسابات المرضى',
      'nav_plans': 'الباقات',
      'add_product': 'إضافة خدمة / صنف',
      'product_name': 'اسم الخدمة / الصنف',
      'pos_cart': 'الفاتورة',
    },
    termOverridesEn: <String, String>{
      'pos_customer': 'Patient (optional)',
      'nav_clients': 'Patients',
      'nav_products': 'Services and items',
      'nav_pos': 'Record visit / sale',
      'nav_debts': 'Patient accounts',
      'nav_plans': 'Packages',
      'add_product': 'Add service / item',
      'product_name': 'Service / item name',
      'pos_cart': 'Invoice',
    },
    sampleCategories: <String>['كشف', 'متابعة', 'تحاليل', 'أدوية ومستلزمات'],
    defaultUnit: 'خدمة',
  );

  static const BusinessTemplate autoWorkshop = BusinessTemplate(
    id: 'auto_workshop',
    labelAr: 'ورشة صيانة سيارات',
    labelEn: 'Auto repair shop',
    descriptionAr: 'أوامر شغل لكل عربية، ساعات العمالة، قطع الغيار من المخزون، ومتابعة الرجوع.',
    descriptionEn: 'Work orders per vehicle, labor hours, parts from stock and comeback tracking.',
    icon: Icons.car_repair_outlined,
    termOverrides: <String, String>{
      'nav_products': 'قطع الغيار والخدمات',
      'nav_pos': 'بيع قطع غيار',
      'nav_debts': 'حسابات العملاء',
      'add_product': 'إضافة قطعة',
      'product_name': 'اسم القطعة',
      'pos_cart': 'الفاتورة',
    },
    termOverridesEn: <String, String>{
      'nav_products': 'Parts and services',
      'nav_pos': 'Sell parts',
      'nav_debts': 'Customer accounts',
      'add_product': 'Add part',
      'product_name': 'Part name',
      'pos_cart': 'Invoice',
    },
    sampleCategories: <String>['زيوت وفلاتر', 'فرامل', 'كهرباء', 'إطارات', 'عفشة'],
    defaultUnit: 'قطعة',
  );

  static const BusinessTemplate hotel = BusinessTemplate(
    id: 'hotel',
    labelAr: 'فندق / شقق فندقية',
    labelEn: 'Hotel / serviced apartments',
    descriptionAr: 'لوحة الغرف، الحجوزات والوصول والمغادرة، فاتورة الإقامة، والإشغال وسعر الغرفة.',
    descriptionEn: 'Room board, bookings, check-in and check-out, stay invoices, occupancy and room rate.',
    icon: Icons.hotel_outlined,
    termOverrides: <String, String>{
      'nav_clients': 'النزلاء',
      'nav_products': 'الخدمات والأصناف',
      'nav_pos': 'بيع خدمة / صنف',
      'nav_debts': 'حسابات النزلاء',
      'add_product': 'إضافة خدمة / صنف',
      'product_name': 'اسم الخدمة / الصنف',
      'pos_cart': 'الفاتورة',
    },
    termOverridesEn: <String, String>{
      'nav_clients': 'Guests',
      'nav_products': 'Services and items',
      'nav_pos': 'Sell service / item',
      'nav_debts': 'Guest accounts',
      'add_product': 'Add service / item',
      'product_name': 'Service / item name',
      'pos_cart': 'Invoice',
    },
    sampleCategories: <String>['مشروبات', 'وجبات', 'غسيل وكي', 'خدمات إضافية'],
    defaultUnit: 'قطعة',
  );

  static const BusinessTemplate onlineStore = BusinessTemplate(
    id: 'online_store',
    labelAr: 'متجر إلكتروني',
    labelEn: 'Online store',
    descriptionAr: 'صفحة متجر برابط للعملاء، طلبات أونلاين مربوطة بالمخزون، توصيل وتحصيل.',
    descriptionEn: 'A store page with a link for customers, online orders tied to stock, delivery and payment.',
    icon: Icons.storefront_outlined,
    termOverrides: <String, String>{
      'nav_clients': 'العملاء',
      'nav_products': 'المنتجات',
      'nav_pos': 'بيع مباشر',
      'nav_debts': 'الحسابات الآجلة',
      'add_product': 'إضافة منتج',
      'product_name': 'اسم المنتج',
      'pos_cart': 'الفاتورة',
    },
    termOverridesEn: <String, String>{
      'nav_clients': 'Customers',
      'nav_products': 'Products',
      'nav_pos': 'Direct sale',
      'nav_debts': 'Credit accounts',
      'add_product': 'Add product',
      'product_name': 'Product name',
      'pos_cart': 'Invoice',
    },
    sampleCategories: <String>['ملابس', 'إكسسوارات', 'إلكترونيات', 'هدايا'],
    defaultUnit: 'قطعة',
  );

  static const BusinessTemplate training = BusinessTemplate(
    id: 'training',
    labelAr: 'مركز تدريب ودروس',
    labelEn: 'Training centre',
    descriptionAr: 'طلاب واشتراكات كورسات، مدرسين، حضور، ومذكرات وأدوات.',
    descriptionEn: 'Students and course subscriptions, teachers, attendance, notes and supplies.',
    icon: Icons.school_outlined,
    termOverrides: <String, String>{
      'nav_clients': 'الطلاب',
      'nav_products': 'الكورسات والمذكرات',
      'nav_pos': 'تحصيل / بيع',
      'nav_debts': 'حسابات الطلاب',
      'nav_plans': 'الكورسات',
      'kpi_subscribers': 'الطلاب',
      'add_product': 'إضافة كورس / مذكرة',
      'product_name': 'اسم الكورس / المذكرة',
      'pos_cart': 'الإيصال',
    },
    termOverridesEn: <String, String>{
      'nav_clients': 'Students',
      'nav_products': 'Courses and notes',
      'nav_pos': 'Collect / sell',
      'nav_debts': 'Student accounts',
      'nav_plans': 'Courses',
      'kpi_subscribers': 'Students',
      'add_product': 'Add course / notes',
      'product_name': 'Course / notes name',
      'pos_cart': 'Receipt',
    },
    sampleCategories: <String>['كورسات', 'مذكرات', 'امتحانات', 'أدوات'],
    defaultUnit: 'اشتراك',
  );

  static const BusinessTemplate services = BusinessTemplate(
    id: 'services',
    labelAr: 'خدمات وصيانة',
    labelEn: 'Services & repair',
    descriptionAr: 'مغاسل، صيانة، ورش: أوامر شغل للعميل، قطع غيار، آجل وتحصيل.',
    descriptionEn: 'Laundries, repair shops, workshops: customer jobs, parts, credit and collection.',
    icon: Icons.build_circle_outlined,
    termOverrides: <String, String>{
      'nav_clients': 'العملاء',
      'nav_products': 'الخدمات وقطع الغيار',
      'nav_pos': 'أمر شغل / فاتورة',
      'nav_debts': 'حسابات العملاء',
      'add_product': 'إضافة خدمة / قطعة',
      'product_name': 'اسم الخدمة / القطعة',
      'pos_cart': 'أمر الشغل',
    },
    termOverridesEn: <String, String>{
      'nav_clients': 'Customers',
      'nav_products': 'Services and spare parts',
      'nav_pos': 'Work order / invoice',
      'nav_debts': 'Customer accounts',
      'add_product': 'Add service / part',
      'product_name': 'Service / part name',
      'pos_cart': 'Work order',
    },
    sampleCategories: <String>['خدمات', 'قطع غيار', 'مستلزمات'],
    defaultUnit: 'خدمة',
  );

  static const BusinessTemplate wholesale = BusinessTemplate(
    id: 'wholesale',
    labelAr: 'جملة وتوزيع',
    labelEn: 'Wholesale & distribution',
    descriptionAr: 'بيع بالجملة، موردين ومشتريات، حسابات آجلة وشيكات، فروع ومخازن.',
    descriptionEn: 'Wholesale selling, suppliers and purchases, credit and cheques, branches and stores.',
    icon: Icons.local_shipping_outlined,
    termOverrides: <String, String>{
      'nav_clients': 'التجار والعملاء',
      'nav_products': 'الأصناف',
      'nav_pos': 'فاتورة بيع',
      'nav_debts': 'الحسابات الآجلة',
      'add_product': 'إضافة صنف',
      'product_name': 'اسم الصنف',
      'pos_cart': 'الفاتورة',
    },
    termOverridesEn: <String, String>{
      'nav_clients': 'Traders and customers',
      'nav_products': 'Items',
      'nav_pos': 'Sales invoice',
      'nav_debts': 'Credit accounts',
      'add_product': 'Add item',
      'product_name': 'Item name',
      'pos_cart': 'Invoice',
    },
    sampleCategories: <String>['مواد غذائية', 'منظفات', 'أدوات منزلية', 'كرتونة'],
    defaultUnit: 'كرتونة',
  );

  static const List<BusinessTemplate> all = <BusinessTemplate>[
    library,
    pharmacy,
    supermarket,
    restaurant,
    retail,
    gym,
    studyCafe,
    fashion,
    electronics,
    bakery,
    salon,
    clinic,
    autoWorkshop,
    hotel,
    onlineStore,
    training,
    services,
    wholesale,
  ];

  static BusinessTemplate byId(String? id) {
    for (final t in all) {
      if (t.id == id) return t;
    }
    return library;
  }
}

/// مفتاح نوع النشاط اللي صاحب الحساب اختاره (المصدر الواحد على السيرفر).
/// مفتاح منفصل عن business_type القديم لأنه بيتحط «library» افتراضياً.
const String kBusinessTypeSetting = 'tenant_business';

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
    AppModule.clinic: false,
  };
  final map = Map<AppModule, bool>.from(allOn);
  // الطاولات للنشاط اللي بيقدّم على طاولات بس (المطعم والكافيه).
  map[AppModule.tables] = template.tracksTables;
  if (template.id == BusinessTemplate.restaurant.id) {
    map[AppModule.plans] = false;
    map[AppModule.tables] = true;
    map[AppModule.kitchen] = true;
  }
  if (template.id == BusinessTemplate.supermarket.id ||
      template.id == BusinessTemplate.fashion.id ||
      template.id == BusinessTemplate.electronics.id ||
      template.id == BusinessTemplate.wholesale.id) {
    map[AppModule.plans] = false;
  }
  if (template.id == BusinessTemplate.bakery.id) {
    map[AppModule.plans] = false;
    map[AppModule.kitchen] = true;
  }
  if (template.id == BusinessTemplate.gym.id) {
    map[AppModule.tables] = false;
    map[AppModule.kitchen] = false;
    map[AppModule.purchases] = false;
    map[AppModule.plans] = true;
  }
  if (template.id == BusinessTemplate.studyCafe.id) {
    // البوفيه والمطبخ (شاي وقهوة وفطور) جزء من مكتبة المذاكرة.
    map[AppModule.kitchen] = true;
    map[AppModule.tables] = false;
  }
  if (template.id == BusinessTemplate.autoWorkshop.id) {
    map[AppModule.kitchen] = false;
    map[AppModule.tables] = false;
    map[AppModule.plans] = false;
  }
  if (template.id == BusinessTemplate.hotel.id) {
    map[AppModule.kitchen] = false;
    map[AppModule.tables] = false;
    map[AppModule.plans] = false;
  }
  if (template.id == BusinessTemplate.onlineStore.id) {
    map[AppModule.kitchen] = false;
    map[AppModule.tables] = false;
    map[AppModule.plans] = false;
  }
  if (template.id == BusinessTemplate.clinic.id) {
    map[AppModule.kitchen] = false;
    map[AppModule.tables] = false;
    map[AppModule.clinic] = true;
  }
  if (template.id == BusinessTemplate.pharmacy.id) {
    map[AppModule.kitchen] = false;
    map[AppModule.tables] = false;
  }
  return map;
}
