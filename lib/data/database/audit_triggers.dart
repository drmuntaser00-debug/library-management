import 'package:sqflite/sqflite.dart';

/// مشغلات سجل التدقيق: تسجل الإضافة/التعديل/الحذف تلقائياً في audit_logs
/// على مستوى قاعدة البيانات، فلا يستطيع أي مسار في التطبيق تجاوزها.
class AuditTriggers {
  AuditTriggers._();

  static Future<void> ensure(Database db) async {
    for (final statement in _statements) {
      await db.execute(statement);
    }
  }

  static const String _ts = "strftime('%Y-%m-%dT%H:%M:%f', 'now')";

  static const List<String> _statements = <String>[
    '''
    CREATE TRIGGER IF NOT EXISTS audit_sales_insert AFTER INSERT ON sales
    BEGIN
      INSERT INTO audit_logs (entity, entity_id, action, summary, created_at)
      VALUES ('sales', CAST(NEW.id AS TEXT), 'insert',
        'invoice ' || NEW.invoice_number || ' | total ' || NEW.total_amount || ' | ' || NEW.payment_method, $_ts);
    END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS audit_sales_update AFTER UPDATE ON sales
    BEGIN
      INSERT INTO audit_logs (entity, entity_id, action, summary, created_at)
      VALUES ('sales', CAST(NEW.id AS TEXT), 'update',
        'invoice ' || NEW.invoice_number || ' | status ' || NEW.status || ' | total ' || NEW.total_amount, $_ts);
    END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS audit_sales_delete AFTER DELETE ON sales
    BEGIN
      INSERT INTO audit_logs (entity, entity_id, action, summary, created_at)
      VALUES ('sales', CAST(OLD.id AS TEXT), 'delete',
        'invoice ' || OLD.invoice_number || ' | total ' || OLD.total_amount, $_ts);
    END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS audit_products_insert AFTER INSERT ON products
    BEGIN
      INSERT INTO audit_logs (entity, entity_id, action, summary, created_at)
      VALUES ('products', CAST(NEW.id AS TEXT), 'insert',
        NEW.name || ' | price ' || NEW.sell_price, $_ts);
    END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS audit_products_update AFTER UPDATE ON products
    BEGIN
      INSERT INTO audit_logs (entity, entity_id, action, summary, created_at)
      VALUES ('products', CAST(NEW.id AS TEXT), 'update',
        NEW.name || ' | price ' || NEW.sell_price || ' | stock ' || NEW.stock, $_ts);
    END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS audit_products_delete AFTER DELETE ON products
    BEGIN
      INSERT INTO audit_logs (entity, entity_id, action, summary, created_at)
      VALUES ('products', CAST(OLD.id AS TEXT), 'delete', OLD.name, $_ts);
    END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS audit_subscribers_insert AFTER INSERT ON subscribers
    BEGIN
      INSERT INTO audit_logs (entity, entity_id, action, summary, created_at)
      VALUES ('subscribers', CAST(NEW.id AS TEXT), 'insert',
        NEW.name || ' | status ' || NEW.status, $_ts);
    END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS audit_subscribers_update AFTER UPDATE ON subscribers
    BEGIN
      INSERT INTO audit_logs (entity, entity_id, action, summary, created_at)
      VALUES ('subscribers', CAST(NEW.id AS TEXT), 'update',
        NEW.name || ' | status ' || NEW.status || ' | debts ' || NEW.debts, $_ts);
    END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS audit_subscribers_delete AFTER DELETE ON subscribers
    BEGIN
      INSERT INTO audit_logs (entity, entity_id, action, summary, created_at)
      VALUES ('subscribers', CAST(OLD.id AS TEXT), 'delete', OLD.name, $_ts);
    END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS audit_payments_insert AFTER INSERT ON payments
    BEGIN
      INSERT INTO audit_logs (entity, entity_id, action, summary, created_at)
      VALUES ('payments', CAST(NEW.id AS TEXT), 'insert',
        NEW.type || ' | amount ' || NEW.amount || ' | ' || COALESCE(NEW.payment_method, ''), $_ts);
    END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS audit_subscriptions_insert AFTER INSERT ON subscriptions
    BEGIN
      INSERT INTO audit_logs (entity, entity_id, action, summary, created_at)
      VALUES ('subscriptions', CAST(NEW.id AS TEXT), 'insert',
        'subscriber ' || NEW.subscriber_id || ' | amount ' || NEW.amount || ' | end ' || NEW.end_date, $_ts);
    END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS audit_users_insert AFTER INSERT ON users
    BEGIN
      INSERT INTO audit_logs (entity, entity_id, action, summary, created_at)
      VALUES ('users', CAST(NEW.id AS TEXT), 'insert',
        NEW.username || ' | role ' || NEW.role, $_ts);
    END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS audit_users_update AFTER UPDATE ON users
    BEGIN
      INSERT INTO audit_logs (entity, entity_id, action, summary, created_at)
      VALUES ('users', CAST(NEW.id AS TEXT), 'update',
        NEW.username || ' | role ' || NEW.role || ' | active ' || NEW.is_active, $_ts);
    END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS audit_branches_insert AFTER INSERT ON branches
    BEGIN
      INSERT INTO audit_logs (entity, entity_id, action, summary, created_at)
      VALUES ('branches', CAST(NEW.id AS TEXT), 'insert', NEW.name, $_ts);
    END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS audit_branches_update AFTER UPDATE ON branches
    BEGIN
      INSERT INTO audit_logs (entity, entity_id, action, summary, created_at)
      VALUES ('branches', CAST(NEW.id AS TEXT), 'update',
        NEW.name || ' | active ' || NEW.is_active, $_ts);
    END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS audit_branches_delete AFTER DELETE ON branches
    BEGIN
      INSERT INTO audit_logs (entity, entity_id, action, summary, created_at)
      VALUES ('branches', CAST(OLD.id AS TEXT), 'delete', OLD.name, $_ts);
    END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS audit_suppliers_insert AFTER INSERT ON suppliers
    BEGIN
      INSERT INTO audit_logs (entity, entity_id, action, summary, created_at)
      VALUES ('suppliers', CAST(NEW.id AS TEXT), 'insert', NEW.name, $_ts);
    END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS audit_suppliers_update AFTER UPDATE ON suppliers
    BEGIN
      INSERT INTO audit_logs (entity, entity_id, action, summary, created_at)
      VALUES ('suppliers', CAST(NEW.id AS TEXT), 'update', NEW.name, $_ts);
    END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS audit_suppliers_delete AFTER DELETE ON suppliers
    BEGIN
      INSERT INTO audit_logs (entity, entity_id, action, summary, created_at)
      VALUES ('suppliers', CAST(OLD.id AS TEXT), 'delete', OLD.name, $_ts);
    END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS audit_purchase_orders_insert AFTER INSERT ON purchase_orders
    BEGIN
      INSERT INTO audit_logs (entity, entity_id, action, summary, created_at)
      VALUES ('purchase_orders', CAST(NEW.id AS TEXT), 'insert',
        'invoice ' || NEW.invoice_no || ' | total ' || NEW.total_amount, $_ts);
    END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS audit_tenant_subscriptions_insert AFTER INSERT ON tenant_subscriptions
    BEGIN
      INSERT INTO audit_logs (entity, entity_id, action, summary, created_at)
      VALUES ('tenant_subscriptions', CAST(NEW.id AS TEXT), 'insert',
        NEW.plan_code || ' | ' || NEW.status || ' | expires ' || COALESCE(NEW.expires_at, 'never'), $_ts);
    END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS audit_tenant_subscriptions_update AFTER UPDATE ON tenant_subscriptions
    BEGIN
      INSERT INTO audit_logs (entity, entity_id, action, summary, created_at)
      VALUES ('tenant_subscriptions', CAST(NEW.id AS TEXT), 'update',
        NEW.plan_code || ' | ' || NEW.status, $_ts);
    END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS audit_loyalty_insert AFTER INSERT ON loyalty_transactions
    BEGIN
      INSERT INTO audit_logs (entity, entity_id, action, summary, created_at)
      VALUES ('loyalty', CAST(NEW.subscriber_id AS TEXT), 'insert',
        NEW.type || ' | points ' || NEW.points, $_ts);
    END
    ''',
  ];
}
