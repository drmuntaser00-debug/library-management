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
  ];
}
