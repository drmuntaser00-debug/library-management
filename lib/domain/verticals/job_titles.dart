import '../../models/user.dart';
import '../../navigation/home_section.dart';

/// وظيفة جاهزة لكل نوع نشاط: الاسم بالعربية/الإنجليزية، الدور والصلاحية،
/// وشاشة البداية التي يهبط عليها الموظف بعد تسجيل الدخول.
class JobTitlePreset {
  const JobTitlePreset({
    required this.id,
    required this.titleAr,
    required this.titleEn,
    required this.role,
    required this.landing,
    required this.permissionsAr,
    required this.permissionsEn,
  });

  final String id;
  final String titleAr;
  final String titleEn;
  final UserRole role;
  final HomeSection landing;
  final String permissionsAr;
  final String permissionsEn;

  String title(String languageCode) => languageCode == 'en' ? titleEn : titleAr;
  String permissions(String languageCode) =>
      languageCode == 'en' ? permissionsEn : permissionsAr;
}

const List<JobTitlePreset> _manager = <JobTitlePreset>[
  JobTitlePreset(
    id: 'manager',
    titleAr: 'مدير',
    titleEn: 'Manager',
    role: UserRole.admin,
    landing: HomeSection.dashboard,
    permissionsAr: 'لوحة المدير وكل الأقسام ما عدا إدارة المستخدمين',
    permissionsEn: 'Manager dashboard and all sections except user management',
  ),
];

const List<JobTitlePreset> _finance = <JobTitlePreset>[
  JobTitlePreset(
    id: 'finance',
    titleAr: 'محاسب / مالية',
    titleEn: 'Finance / Accountant',
    role: UserRole.accountant,
    landing: HomeSection.reports,
    permissionsAr: 'المحاسبة، التقارير، الديون، ولوحة المتابعة',
    permissionsEn: 'Accounting, reports, debts and dashboard',
  ),
];

const List<JobTitlePreset> _cashier = <JobTitlePreset>[
  JobTitlePreset(
    id: 'cashier',
    titleAr: 'كاشير',
    titleEn: 'Cashier',
    role: UserRole.cashier,
    landing: HomeSection.pos,
    permissionsAr: 'نقطة البيع، الإيصالات، وسجل المبيعات',
    permissionsEn: 'POS, receipts and sales history',
  ),
];

const List<JobTitlePreset> _generalStaff = <JobTitlePreset>[
  ..._manager,
  ..._cashier,
  JobTitlePreset(
    id: 'staff',
    titleAr: 'موظف مبيعات',
    titleEn: 'Sales staff',
    role: UserRole.employee,
    landing: HomeSection.pos,
    permissionsAr: 'البيع، العملاء، الأصناف، والديون',
    permissionsEn: 'Sales, customers, products and debts',
  ),
  JobTitlePreset(
    id: 'stockkeeper',
    titleAr: 'أمين مخزن',
    titleEn: 'Stock keeper',
    role: UserRole.stockkeeper,
    landing: HomeSection.inventory,
    permissionsAr: 'المخزون، الأصناف، والمشتريات',
    permissionsEn: 'Inventory, products and purchases',
  ),
  ..._finance,
];

const Map<String, List<JobTitlePreset>> _presets = <String, List<JobTitlePreset>>{
  'fashion': _generalStaff,
  'electronics': _generalStaff,
  'bakery': _generalStaff,
  'wholesale': _generalStaff,
  'services': _generalStaff,
  'clinic': <JobTitlePreset>[
    ..._manager,
    JobTitlePreset(
      id: 'doctor',
      titleAr: 'طبيب',
      titleEn: 'Doctor',
      role: UserRole.doctor,
      landing: HomeSection.clinic,
      permissionsAr: 'طابوره، الملف الطبي، الروشتة وطلب الفحوصات',
      permissionsEn: 'Own queue, medical file, prescriptions and test requests',
    ),
    JobTitlePreset(
      id: 'reception',
      titleAr: 'استقبال',
      titleEn: 'Reception',
      role: UserRole.receptionist,
      landing: HomeSection.clinic,
      permissionsAr: 'تسجيل الوصول، الطوابير، المواعيد والتحصيل، بدون الملف الطبي',
      permissionsEn: 'Check-in, queues, appointments and payments, without the medical file',
    ),
    JobTitlePreset(
      id: 'lab',
      titleAr: 'فني معمل',
      titleEn: 'Lab technician',
      role: UserRole.lab_technician,
      landing: HomeSection.clinic,
      permissionsAr: 'طابور المعمل، الفحوصات المطلوبة ونتائجها، بدون التشخيص',
      permissionsEn: 'Lab queue, requested tests and results, without the diagnosis',
    ),
    JobTitlePreset(
      id: 'pharmacist',
      titleAr: 'صيدلي',
      titleEn: 'Pharmacist',
      role: UserRole.pharmacist,
      landing: HomeSection.clinic,
      permissionsAr: 'طابور الصيدلية، صرف الروشتة والتحصيل، والمخزون، بدون التشخيص',
      permissionsEn: 'Pharmacy queue, dispensing and billing, and stock, without the diagnosis',
    ),
    ..._cashier,
    ..._finance,
  ],
  'auto_workshop': _generalStaff,
  'hotel': _generalStaff,
  'online_store': _generalStaff,
  'salon': <JobTitlePreset>[
    ..._manager,
    JobTitlePreset(
      id: 'reception',
      titleAr: 'استقبال',
      titleEn: 'Reception',
      role: UserRole.receptionist,
      landing: HomeSection.clients,
      permissionsAr: 'العملاء، الباقات، والتحصيل',
      permissionsEn: 'Clients, packages and payments',
    ),
    ..._cashier,
    ..._finance,
  ],
  'training': <JobTitlePreset>[
    ..._manager,
    JobTitlePreset(
      id: 'secretary',
      titleAr: 'سكرتارية',
      titleEn: 'Front desk',
      role: UserRole.receptionist,
      landing: HomeSection.clients,
      permissionsAr: 'الطلاب، الكورسات، والتحصيل',
      permissionsEn: 'Students, courses and payments',
    ),
    JobTitlePreset(
      id: 'teacher',
      titleAr: 'مدرس',
      titleEn: 'Teacher',
      role: UserRole.coach,
      landing: HomeSection.dashboard,
      permissionsAr: 'لوحة المتابعة وحضوره',
      permissionsEn: 'Dashboard and own attendance',
    ),
    ..._finance,
  ],
  'restaurant': <JobTitlePreset>[
    ..._manager,
    JobTitlePreset(
      id: 'cook',
      titleAr: 'شيف / طباخ',
      titleEn: 'Cook / Chef',
      role: UserRole.kitchen,
      landing: HomeSection.kitchen,
      permissionsAr: 'شاشة المطبخ فقط: الطلبات، التحضير، والجاهز بدون أسعار',
      permissionsEn: 'Kitchen display only: orders, preparing and ready, no prices',
    ),
    JobTitlePreset(
      id: 'waiter',
      titleAr: 'ويتر',
      titleEn: 'Waiter',
      role: UserRole.waiter,
      landing: HomeSection.tables,
      permissionsAr: 'الطاولات والطلبات وشاشة المطبخ',
      permissionsEn: 'Tables, orders and kitchen display',
    ),
    ..._cashier,
    ..._finance,
  ],
  'pharmacy': <JobTitlePreset>[
    ..._manager,
    JobTitlePreset(
      id: 'pharmacist',
      titleAr: 'صيدلي',
      titleEn: 'Pharmacist',
      role: UserRole.pharmacist,
      landing: HomeSection.pos,
      permissionsAr: 'البيع، الأصناف، المخزون، والصلاحية',
      permissionsEn: 'Sales, products, stock and expiry',
    ),
    ..._cashier,
    JobTitlePreset(
      id: 'stockkeeper',
      titleAr: 'أمين مخزن',
      titleEn: 'Stock keeper',
      role: UserRole.stockkeeper,
      landing: HomeSection.inventory,
      permissionsAr: 'المخزون، الأصناف، والمشتريات',
      permissionsEn: 'Inventory, products and purchases',
    ),
    ..._finance,
  ],
  'supermarket': <JobTitlePreset>[
    ..._manager,
    ..._cashier,
    JobTitlePreset(
      id: 'stockkeeper',
      titleAr: 'أمين مخزن',
      titleEn: 'Stock keeper',
      role: UserRole.stockkeeper,
      landing: HomeSection.inventory,
      permissionsAr: 'المخزون، الأصناف، والمشتريات',
      permissionsEn: 'Inventory, products and purchases',
    ),
    ..._finance,
  ],
  'gym': <JobTitlePreset>[
    ..._manager,
    JobTitlePreset(
      id: 'receptionist',
      titleAr: 'استقبال',
      titleEn: 'Receptionist',
      role: UserRole.receptionist,
      landing: HomeSection.clients,
      permissionsAr: 'الأعضاء، الاشتراكات، البيع، والديون',
      permissionsEn: 'Members, subscriptions, sales and debts',
    ),
    JobTitlePreset(
      id: 'coach',
      titleAr: 'مدرب',
      titleEn: 'Coach',
      role: UserRole.coach,
      landing: HomeSection.dashboard,
      permissionsAr: 'لوحة متابعة فقط',
      permissionsEn: 'Dashboard view only',
    ),
    ..._finance,
  ],
  'library': <JobTitlePreset>[
    ..._manager,
    JobTitlePreset(
      id: 'librarian',
      titleAr: 'أمين مكتبة',
      titleEn: 'Librarian',
      role: UserRole.employee,
      landing: HomeSection.pos,
      permissionsAr: 'البيع، العملاء، الأصناف، والديون',
      permissionsEn: 'Sales, customers, products and debts',
    ),
    ..._cashier,
    ..._finance,
  ],
  'retail': <JobTitlePreset>[
    ..._manager,
    ..._cashier,
    JobTitlePreset(
      id: 'stockkeeper',
      titleAr: 'أمين مخزن',
      titleEn: 'Stock keeper',
      role: UserRole.stockkeeper,
      landing: HomeSection.inventory,
      permissionsAr: 'المخزون، الأصناف، والمشتريات',
      permissionsEn: 'Inventory, products and purchases',
    ),
    ..._finance,
  ],
};

/// قائمة الوظائف الجاهزة لنوع نشاط معيّن (أو قائمة المكتبة كافتراضي).
List<JobTitlePreset> jobTitlePresetsFor(String? businessId) {
  final key = (businessId ?? '').trim().toLowerCase();
  return _presets[key] ?? _presets['library']!;
}

/// يبحث عن وظيفة جاهزة باسمها الظاهر (عربي أو إنجليزي) أو معرّفها.
JobTitlePreset? findJobTitlePreset(String? businessId, String? title) {
  final value = (title ?? '').trim().toLowerCase();
  if (value.isEmpty) return null;
  for (final preset in jobTitlePresetsFor(businessId)) {
    if (preset.id.toLowerCase() == value ||
        preset.titleAr.toLowerCase() == value ||
        preset.titleEn.toLowerCase() == value) {
      return preset;
    }
  }
  return null;
}
