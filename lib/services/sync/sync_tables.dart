/// الجداول التي يُسمح بمزامنتها. جدول settings مستثنى لأنه يحتوي إعدادات الجهاز
/// (عنوان السيرفر والرمز) ولا يجب أن ينتقل لجهاز آخر. جدول sync_outbox جدول تشغيلي.
class SyncTables {
  SyncTables._();

  static const List<String> entities = <String>[
    'branches',
    'subscription_plans',
    'users',
    'employees',
    'subscribers',
    'subscriptions',
    'products',
    'product_stock',
    'product_batches',
    'restaurant_tables',
    'inventory_movements',
    'sales',
    'sale_items',
    'payments',
    'debts',
    'appointments',
    'work_orders',
    'work_order_items',
    'hotel_rooms',
    'room_bookings',
    'clinic_visits',
    'medical_records',
    'prescription_items',
    'lab_orders',
    'doctor_profiles',
    'patient_profiles',
    'product_recipes',
  ];

  /// بيانات طبية بتتزامن على شبكة المحل بس (السيرفر بيطبّق صلاحية كل موظف)،
  /// وما بتطلعش على المزامنة السحابية، لأن كل أعضاء فريق المحل في السحابة
  /// يقدروا يقروا صفوفها هناك.
  static const Set<String> localNetworkOnly = <String>{
    'medical_records',
    'prescription_items',
    'lab_orders',
    // الزيارة فيها الإحالة والتحويل والحجز: بتفضل على شبكة العيادة.
    'clinic_visits',
    // تاريخ الميلاد والنوع بيفضلوا على شبكة العيادة.
    'patient_profiles',
  };
}
