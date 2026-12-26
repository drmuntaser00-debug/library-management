import '../../models/user.dart';
import 'business_template.dart';

/// دور وظيفي مع اسمه ووصفه لكل نشاط.
class RoleTemplate {
  const RoleTemplate({
    required this.role,
    required this.labelAr,
    required this.labelEn,
    required this.descriptionAr,
    required this.descriptionEn,
  });

  final UserRole role;
  final String labelAr;
  final String labelEn;
  final String descriptionAr;
  final String descriptionEn;

  String label(String languageCode) => languageCode == 'en' ? labelEn : labelAr;
  String description(String languageCode) => languageCode == 'en' ? descriptionEn : descriptionAr;
}

const Map<UserRole, RoleTemplate> _registry = <UserRole, RoleTemplate>{
  UserRole.superAdmin: RoleTemplate(
    role: UserRole.superAdmin,
    labelAr: 'مسؤول عام',
    labelEn: 'Super admin',
    descriptionAr: 'كل الصلاحيات بما فيها إدارة المستخدمين',
    descriptionEn: 'All permissions including users',
  ),
  UserRole.admin: RoleTemplate(
    role: UserRole.admin,
    labelAr: 'مدير',
    labelEn: 'Manager',
    descriptionAr: 'كل الصلاحيات عدا إدارة المستخدمين',
    descriptionEn: 'All permissions except user management',
  ),
  UserRole.branch_manager: RoleTemplate(
    role: UserRole.branch_manager,
    labelAr: 'مدير فرع',
    labelEn: 'Branch manager',
    descriptionAr: 'إدارة كاملة لفرعه فقط: بيع، مخزون، عملاء، موظفين وتقارير بدون فروع أخرى',
    descriptionEn: 'Full management of their own branch only (no other branches)',
  ),
  UserRole.employee: RoleTemplate(
    role: UserRole.employee,
    labelAr: 'موظف عام',
    labelEn: 'General staff',
    descriptionAr: 'تشغيل يومي: بيع، مخزون، عملاء، ديون',
    descriptionEn: 'Daily operations: sales, stock, clients, debts',
  ),
  UserRole.cashier: RoleTemplate(
    role: UserRole.cashier,
    labelAr: 'كاشير',
    labelEn: 'Cashier',
    descriptionAr: 'شاشة البيع والإيصالات وسجل المبيعات فقط',
    descriptionEn: 'POS, receipts and sales history only',
  ),
  UserRole.kitchen: RoleTemplate(
    role: UserRole.kitchen,
    labelAr: 'مطبخ',
    labelEn: 'Kitchen',
    descriptionAr: 'شاشة المطبخ فقط: الطلبات والتحضير والجاهز بدون أسعار',
    descriptionEn: 'Kitchen display only: orders/preparing/ready, no prices',
  ),
  UserRole.waiter: RoleTemplate(
    role: UserRole.waiter,
    labelAr: 'ويتر',
    labelEn: 'Waiter',
    descriptionAr: 'الطاولات والطلبات فقط',
    descriptionEn: 'Tables and orders only',
  ),
  UserRole.pharmacist: RoleTemplate(
    role: UserRole.pharmacist,
    labelAr: 'صيدلي',
    labelEn: 'Pharmacist',
    descriptionAr: 'البيع والأصناف والمخزون والصلاحية',
    descriptionEn: 'Sales, products, stock and expiry',
  ),
  UserRole.stockkeeper: RoleTemplate(
    role: UserRole.stockkeeper,
    labelAr: 'أمين مخزن',
    labelEn: 'Stock keeper',
    descriptionAr: 'الأصناف والمخزون والمشتريات',
    descriptionEn: 'Products, stock and purchases',
  ),
  UserRole.receptionist: RoleTemplate(
    role: UserRole.receptionist,
    labelAr: 'استقبال',
    labelEn: 'Receptionist',
    descriptionAr: 'الأعضاء والاشتراكات والبيع والديون',
    descriptionEn: 'Members, subscriptions, sales and debts',
  ),
  UserRole.coach: RoleTemplate(
    role: UserRole.coach,
    labelAr: 'مدرب',
    labelEn: 'Coach',
    descriptionAr: 'لوحة متابعة فقط',
    descriptionEn: 'Dashboard view only',
  ),
  UserRole.accountant: RoleTemplate(
    role: UserRole.accountant,
    labelAr: 'محاسب',
    labelEn: 'Accountant',
    descriptionAr: 'المحاسبة والتقارير والديون فقط',
    descriptionEn: 'Accounting, reports and debts only',
  ),
  UserRole.doctor: RoleTemplate(
    role: UserRole.doctor,
    labelAr: 'طبيب',
    labelEn: 'Doctor',
    descriptionAr: 'طابوره والملف الطبي والروشتة والفحوصات',
    descriptionEn: 'Own queue, medical file, prescriptions and tests',
  ),
  UserRole.lab_technician: RoleTemplate(
    role: UserRole.lab_technician,
    labelAr: 'فني معمل',
    labelEn: 'Lab technician',
    descriptionAr: 'طابور المعمل والفحوصات ونتائجها، بدون التشخيص',
    descriptionEn: 'Lab queue, tests and results, without the diagnosis',
  ),
};

RoleTemplate roleTemplate(UserRole role) =>
    _registry[role] ?? _registry[UserRole.employee]!;

String roleLabel(UserRole role, String languageCode) => roleTemplate(role).label(languageCode);

List<UserRole> rolesForTemplate(BusinessTemplate template) {
  switch (template.id) {
    case 'pharmacy':
      return <UserRole>[
        UserRole.admin,
        UserRole.pharmacist,
        UserRole.cashier,
        UserRole.stockkeeper,
        UserRole.accountant,
      ];
    case 'supermarket':
      return <UserRole>[
        UserRole.admin,
        UserRole.cashier,
        UserRole.stockkeeper,
        UserRole.accountant,
      ];
    case 'restaurant':
      return <UserRole>[
        UserRole.admin,
        UserRole.cashier,
        UserRole.kitchen,
        UserRole.waiter,
        UserRole.accountant,
      ];
    case 'gym':
      return <UserRole>[
        UserRole.admin,
        UserRole.receptionist,
        UserRole.coach,
        UserRole.accountant,
      ];
    case 'retail':
      return <UserRole>[
        UserRole.admin,
        UserRole.cashier,
        UserRole.stockkeeper,
        UserRole.accountant,
      ];
    case 'clinic':
      return <UserRole>[
        UserRole.admin,
        UserRole.doctor,
        UserRole.receptionist,
        UserRole.lab_technician,
        UserRole.pharmacist,
        UserRole.cashier,
        UserRole.accountant,
      ];
    case 'study_cafe':
      return <UserRole>[
        UserRole.admin,
        UserRole.cashier,
        UserRole.employee,
        UserRole.accountant,
      ];
    case 'library':
    default:
      return <UserRole>[
        UserRole.admin,
        UserRole.employee,
        UserRole.cashier,
        UserRole.accountant,
      ];
  }
}
