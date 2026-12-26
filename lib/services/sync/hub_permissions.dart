import '../../models/user.dart';
import '../security/permissions.dart';
import 'sync_tables.dart';

/// صلاحيات جداول المزامنة على المركز حسب دور المستخدم:
/// كل دور يسحب ويدفع فقط الجداول التي تسمح بها صلاحياته.
class HubPermissions {
  HubPermissions._();

  static const Map<String, Set<AppPermission>> _read = <String, Set<AppPermission>>{
    'branches': <AppPermission>{AppPermission.manageBranches, AppPermission.manageSettings},
    'subscription_plans': <AppPermission>{
      AppPermission.managePlans,
      AppPermission.manageSales,
      AppPermission.viewReports,
    },
    'users': <AppPermission>{AppPermission.manageUsers, AppPermission.manageEmployees},
    'employees': <AppPermission>{AppPermission.manageEmployees},
    'subscribers': <AppPermission>{
      AppPermission.manageSubscribers,
      AppPermission.manageSales,
      AppPermission.manageDebts,
      AppPermission.viewDashboard,
    },
    'subscriptions': <AppPermission>{AppPermission.manageSubscribers, AppPermission.manageSales},
    'debts': <AppPermission>{
      AppPermission.manageDebts,
      AppPermission.manageSubscribers,
      AppPermission.manageSales,
    },
    'products': <AppPermission>{
      AppPermission.manageProducts,
      AppPermission.manageInventory,
      AppPermission.manageSales,
      AppPermission.viewKitchen,
      AppPermission.viewDashboard,
    },
    'product_stock': <AppPermission>{
      AppPermission.manageProducts,
      AppPermission.manageInventory,
      AppPermission.manageSales,
      AppPermission.viewDashboard,
    },
    'product_batches': <AppPermission>{
      AppPermission.manageProducts,
      AppPermission.manageInventory,
      AppPermission.viewDashboard,
    },
    'restaurant_tables': <AppPermission>{
      AppPermission.manageSales,
      AppPermission.viewKitchen,
      AppPermission.viewDashboard,
    },
    'inventory_movements': <AppPermission>{AppPermission.manageInventory, AppPermission.manageProducts},
    'sales': <AppPermission>{
      AppPermission.manageSales,
      AppPermission.viewKitchen,
      AppPermission.viewDashboard,
      AppPermission.viewReports,
      AppPermission.manageDebts,
    },
    'sale_items': <AppPermission>{
      AppPermission.manageSales,
      AppPermission.viewKitchen,
      AppPermission.viewDashboard,
      AppPermission.viewReports,
      AppPermission.manageDebts,
    },
    'payments': <AppPermission>{
      AppPermission.manageSales,
      AppPermission.viewDashboard,
      AppPermission.viewReports,
      AppPermission.manageDebts,
    },
    'appointments': <AppPermission>{AppPermission.manageSales, AppPermission.clinicQueue, AppPermission.viewReports},
    'work_orders': <AppPermission>{AppPermission.manageSales, AppPermission.viewReports},
    'work_order_items': <AppPermission>{AppPermission.manageSales, AppPermission.viewReports},
    'hotel_rooms': <AppPermission>{AppPermission.manageSales, AppPermission.viewReports},
    'room_bookings': <AppPermission>{AppPermission.manageSales, AppPermission.viewReports},
    // طابور العيادة: أسماء ومحطات بس، من غير أي تفاصيل طبية.
    'clinic_visits': <AppPermission>{AppPermission.clinicQueue, AppPermission.viewReports},
    // الملف الطبي: صاحب صلاحية الملف الطبي بس (الطبيب ومدير المحل).
    'medical_records': <AppPermission>{AppPermission.viewMedical},
    // الروشتة: الطبيب والصيدلية (من غير التشخيص).
    'prescription_items': <AppPermission>{AppPermission.viewMedical, AppPermission.dispenseMedicine},
    // الفحوصات ونتائجها: الطبيب والمعمل.
    'lab_orders': <AppPermission>{AppPermission.viewMedical, AppPermission.labWork},
    // الأطباء وشيفتاتهم: كل أجهزة العيادة (الاستقبال بيحجز على الطبيب).
    'doctor_profiles': <AppPermission>{AppPermission.clinicQueue, AppPermission.viewReports},
    // بيانات المريض الأساسية: الاستقبال والطبيب.
    'patient_profiles': <AppPermission>{AppPermission.clinicQueue, AppPermission.manageSubscribers},
    'product_recipes': <AppPermission>{
      AppPermission.manageProducts,
      AppPermission.manageInventory,
      AppPermission.manageSales,
      AppPermission.viewKitchen,
    },
  };

  static const Map<String, Set<AppPermission>> _write = <String, Set<AppPermission>>{
    'branches': <AppPermission>{AppPermission.manageBranches},
    'subscription_plans': <AppPermission>{AppPermission.managePlans},
    'users': <AppPermission>{AppPermission.manageUsers},
    'employees': <AppPermission>{AppPermission.manageEmployees},
    'subscribers': <AppPermission>{AppPermission.manageSubscribers},
    'subscriptions': <AppPermission>{AppPermission.manageSubscribers},
    'debts': <AppPermission>{AppPermission.manageDebts, AppPermission.manageSales},
    'products': <AppPermission>{AppPermission.manageProducts, AppPermission.manageInventory},
    'product_stock': <AppPermission>{AppPermission.manageProducts, AppPermission.manageInventory},
    'product_batches': <AppPermission>{AppPermission.manageProducts, AppPermission.manageInventory},
    'restaurant_tables': <AppPermission>{AppPermission.manageSales},
    'inventory_movements': <AppPermission>{AppPermission.manageInventory, AppPermission.manageProducts},
    'sales': <AppPermission>{AppPermission.manageSales, AppPermission.viewKitchen},
    'sale_items': <AppPermission>{AppPermission.manageSales, AppPermission.viewKitchen},
    'payments': <AppPermission>{AppPermission.manageSales},
    'appointments': <AppPermission>{AppPermission.manageSales, AppPermission.clinicQueue},
    'work_orders': <AppPermission>{AppPermission.manageSales},
    'work_order_items': <AppPermission>{AppPermission.manageSales},
    'hotel_rooms': <AppPermission>{AppPermission.manageSales},
    'room_bookings': <AppPermission>{AppPermission.manageSales},
    'clinic_visits': <AppPermission>{AppPermission.clinicQueue},
    'medical_records': <AppPermission>{AppPermission.viewMedical},
    'prescription_items': <AppPermission>{AppPermission.viewMedical, AppPermission.dispenseMedicine},
    'lab_orders': <AppPermission>{AppPermission.viewMedical, AppPermission.labWork},
    // الطبيب بيسجل حضوره من جهازه، والإدارة بتعدّل الشيفت.
    'doctor_profiles': <AppPermission>{AppPermission.clinicQueue, AppPermission.manageUsers},
    'patient_profiles': <AppPermission>{AppPermission.clinicQueue, AppPermission.manageSubscribers},
    'product_recipes': <AppPermission>{AppPermission.manageProducts, AppPermission.manageInventory},
  };

  /// أعمدة المستخدمين اللي بتروح لأجهزة العيادة (أسماء الأطباء بس).
  static const List<String> doctorDirectoryColumns = <String>[
    'id',
    'username',
    'full_name',
    'role',
    'branch_id',
    'is_active',
    'created_at',
    'updated_at',
    'deleted_at',
  ];

  static bool canReadTable(UserRole role, String table, {Set<String>? allowedScreens}) {
    if (!SyncTables.entities.contains(table)) return false;
    final allowed = _read[table];
    if (allowed == null) return false;
    final perms = effectivePermissions(role, allowedScreens);
    return allowed.any(perms.contains);
  }

  static bool canWriteTable(UserRole role, String table, {Set<String>? allowedScreens}) {
    if (!SyncTables.entities.contains(table)) return false;
    final allowed = _write[table];
    if (allowed == null) return false;
    final perms = effectivePermissions(role, allowedScreens);
    return allowed.any(perms.contains);
  }

  static List<String> readableTables(UserRole role, {Set<String>? allowedScreens}) =>
      SyncTables.entities
          .where((table) => canReadTable(role, table, allowedScreens: allowedScreens))
          .toList();

  static List<String> writableTables(UserRole role, {Set<String>? allowedScreens}) =>
      SyncTables.entities
          .where((table) => canWriteTable(role, table, allowedScreens: allowedScreens))
          .toList();
}
