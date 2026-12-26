import 'package:sqflite/sqflite.dart';

/// مشغلات سجل التدقيق: تسجّل الإضافة/التعديل/الحذف تلقائياً في audit_logs
/// على مستوى قاعدة البيانات، فلا يستطيع أي مسار في التطبيق تجاوزها.
/// كل سطر يسجّل الفاعل (user_id / user_name من جدول app_session) والوقت المحلي.
class AuditTriggers {
  AuditTriggers._();

  /// الوقت المحلي للجهاز (بدون Z) حتى يظهر في السجل بتوقيت المستخدم.
  static const String _ts = "strftime('%Y-%m-%dT%H:%M:%f', 'now', 'localtime')";
  static const String _actorId = '(SELECT user_id FROM app_session WHERE id = 1)';
  static const String _actorName = '(SELECT user_name FROM app_session WHERE id = 1)';

  static String _insert(String entity, String idExpr, String action, String summary) {
    return "INSERT INTO audit_logs (entity, entity_id, action, summary, created_at, user_id, user_name) "
        "VALUES ('$entity', $idExpr, '$action', $summary, $_ts, $_actorId, $_actorName)";
  }

  static List<String> _buildStatements() {
    final out = <String>[];
    void add(String name, String timing, String table, String body) {
      out.add('DROP TRIGGER IF EXISTS $name');
      out.add('CREATE TRIGGER $name $timing ON $table BEGIN $body; END');
    }

    // ---- المبيعات ----
    add(
      'audit_sales_insert',
      'AFTER INSERT',
      'sales',
      _insert(
        'sales',
        'CAST(NEW.id AS TEXT)',
        'insert',
        "'invoice ' || NEW.invoice_number || ' | total ' || NEW.total_amount || ' | ' || NEW.payment_method",
      ),
    );
    add(
      'audit_sales_update',
      'AFTER UPDATE',
      'sales',
      _insert(
        'sales',
        'CAST(NEW.id AS TEXT)',
        'update',
        "'invoice ' || NEW.invoice_number || ' | status ' || NEW.status || ' | total ' || NEW.total_amount",
      ),
    );
    add(
      'audit_sales_delete',
      'AFTER DELETE',
      'sales',
      _insert(
        'sales',
        'CAST(OLD.id AS TEXT)',
        'delete',
        "'invoice ' || OLD.invoice_number || ' | total ' || OLD.total_amount",
      ),
    );

    // ---- المنتجات ----
    add(
      'audit_products_insert',
      'AFTER INSERT',
      'products',
      _insert(
        'products',
        'CAST(NEW.id AS TEXT)',
        'insert',
        "NEW.name || ' | price ' || NEW.sell_price",
      ),
    );
    add(
      'audit_products_update',
      'AFTER UPDATE',
      'products',
      _insert(
        'products',
        'CAST(NEW.id AS TEXT)',
        'update',
        "NEW.name || ' | price ' || NEW.sell_price || ' | stock ' || NEW.stock",
      ),
    );
    add(
      'audit_products_delete',
      'AFTER DELETE',
      'products',
      _insert('products', 'CAST(OLD.id AS TEXT)', 'delete', 'OLD.name'),
    );

    // ---- المشتركون ----
    add(
      'audit_subscribers_insert',
      'AFTER INSERT',
      'subscribers',
      _insert(
        'subscribers',
        'CAST(NEW.id AS TEXT)',
        'insert',
        "NEW.name || ' | status ' || NEW.status",
      ),
    );
    add(
      'audit_subscribers_update',
      'AFTER UPDATE',
      'subscribers',
      _insert(
        'subscribers',
        'CAST(NEW.id AS TEXT)',
        'update',
        "NEW.name || ' | status ' || NEW.status || ' | debts ' || NEW.debts",
      ),
    );
    add(
      'audit_subscribers_delete',
      'AFTER DELETE',
      'subscribers',
      _insert('subscribers', 'CAST(OLD.id AS TEXT)', 'delete', 'OLD.name'),
    );

    // ---- المدفوعات والاشتراكات والديون ----
    add(
      'audit_payments_insert',
      'AFTER INSERT',
      'payments',
      _insert(
        'payments',
        'CAST(NEW.id AS TEXT)',
        'insert',
        "NEW.type || ' | amount ' || NEW.amount || ' | ' || COALESCE(NEW.payment_method, '')",
      ),
    );
    add(
      'audit_debts_insert',
      'AFTER INSERT',
      'debts',
      _insert(
        'debts',
        'CAST(NEW.id AS TEXT)',
        'insert',
        "NEW.type || ' | amount ' || NEW.amount || ' | balance ' || NEW.balance_after",
      ),
    );
    add(
      'audit_subscriptions_insert',
      'AFTER INSERT',
      'subscriptions',
      _insert(
        'subscriptions',
        'CAST(NEW.id AS TEXT)',
        'insert',
        "'subscriber ' || NEW.subscriber_id || ' | amount ' || NEW.amount || ' | end ' || NEW.end_date",
      ),
    );

    // ---- المستخدمون ----
    add(
      'audit_users_insert',
      'AFTER INSERT',
      'users',
      _insert(
        'users',
        'CAST(NEW.id AS TEXT)',
        'insert',
        "NEW.username || ' | role ' || NEW.role",
      ),
    );
    add(
      'audit_users_update',
      'AFTER UPDATE',
      'users',
      _insert(
        'users',
        'CAST(NEW.id AS TEXT)',
        'update',
        "NEW.username || ' | role ' || NEW.role || ' | active ' || NEW.is_active",
      ),
    );

    // ---- الفروع ----
    add(
      'audit_branches_insert',
      'AFTER INSERT',
      'branches',
      _insert('branches', 'CAST(NEW.id AS TEXT)', 'insert', 'NEW.name'),
    );
    add(
      'audit_branches_update',
      'AFTER UPDATE',
      'branches',
      _insert(
        'branches',
        'CAST(NEW.id AS TEXT)',
        'update',
        "NEW.name || ' | active ' || NEW.is_active",
      ),
    );
    add(
      'audit_branches_delete',
      'AFTER DELETE',
      'branches',
      _insert('branches', 'CAST(OLD.id AS TEXT)', 'delete', 'OLD.name'),
    );

    // ---- الموردون والمشتريات ----
    add(
      'audit_suppliers_insert',
      'AFTER INSERT',
      'suppliers',
      _insert('suppliers', 'CAST(NEW.id AS TEXT)', 'insert', 'NEW.name'),
    );
    add(
      'audit_suppliers_update',
      'AFTER UPDATE',
      'suppliers',
      _insert('suppliers', 'CAST(NEW.id AS TEXT)', 'update', 'NEW.name'),
    );
    add(
      'audit_suppliers_delete',
      'AFTER DELETE',
      'suppliers',
      _insert('suppliers', 'CAST(OLD.id AS TEXT)', 'delete', 'OLD.name'),
    );
    add(
      'audit_purchase_orders_insert',
      'AFTER INSERT',
      'purchase_orders',
      _insert(
        'purchase_orders',
        'CAST(NEW.id AS TEXT)',
        'insert',
        "'invoice ' || NEW.invoice_no || ' | total ' || NEW.total_amount",
      ),
    );
    add(
      'audit_purchase_orders_update',
      'AFTER UPDATE',
      'purchase_orders',
      _insert(
        'purchase_orders',
        'CAST(NEW.id AS TEXT)',
        'update',
        "'invoice ' || NEW.invoice_no || ' | total ' || NEW.total_amount",
      ),
    );
    add(
      'audit_purchase_orders_delete',
      'AFTER DELETE',
      'purchase_orders',
      _insert(
        'purchase_orders',
        'CAST(OLD.id AS TEXT)',
        'delete',
        "'invoice ' || OLD.invoice_no || ' | total ' || OLD.total_amount",
      ),
    );

    // ---- اشتراكات المنصة والولاء ----
    add(
      'audit_tenant_subscriptions_insert',
      'AFTER INSERT',
      'tenant_subscriptions',
      _insert(
        'tenant_subscriptions',
        'CAST(NEW.id AS TEXT)',
        'insert',
        "NEW.plan_code || ' | ' || NEW.status || ' | expires ' || COALESCE(NEW.expires_at, 'never')",
      ),
    );
    add(
      'audit_tenant_subscriptions_update',
      'AFTER UPDATE',
      'tenant_subscriptions',
      _insert(
        'tenant_subscriptions',
        'CAST(NEW.id AS TEXT)',
        'update',
        "NEW.plan_code || ' | ' || NEW.status",
      ),
    );
    add(
      'audit_loyalty_insert',
      'AFTER INSERT',
      'loyalty_transactions',
      _insert(
        'loyalty',
        'CAST(NEW.subscriber_id AS TEXT)',
        'insert',
        "NEW.type || ' | points ' || NEW.points",
      ),
    );

    // ---- المخزون والحركات ----
    add(
      'audit_inventory_movements_insert',
      'AFTER INSERT',
      'inventory_movements',
      _insert(
        'inventory_movements',
        'CAST(NEW.id AS TEXT)',
        'insert',
        "'product ' || NEW.product_id || ' | ' || NEW.type || ' | qty ' || NEW.quantity || ' | stock ' || NEW.old_stock || ' -> ' || NEW.new_stock",
      ),
    );

    // ---- المحاسبة: المصروفات والمرتبات ورأس المال ----
    add(
      'audit_expenses_insert',
      'AFTER INSERT',
      'expenses',
      _insert(
        'expenses',
        'CAST(NEW.id AS TEXT)',
        'insert',
        "NEW.category || ' | amount ' || NEW.amount || ' | ' || NEW.status",
      ),
    );
    add(
      'audit_expenses_update',
      'AFTER UPDATE',
      'expenses',
      _insert(
        'expenses',
        'CAST(NEW.id AS TEXT)',
        'update',
        "NEW.category || ' | amount ' || NEW.amount || ' | ' || NEW.status",
      ),
    );
    add(
      'audit_expenses_delete',
      'AFTER DELETE',
      'expenses',
      _insert(
        'expenses',
        'CAST(OLD.id AS TEXT)',
        'delete',
        "OLD.category || ' | amount ' || OLD.amount",
      ),
    );
    add(
      'audit_monthly_salaries_insert',
      'AFTER INSERT',
      'monthly_salaries',
      _insert(
        'monthly_salaries',
        'CAST(NEW.id AS TEXT)',
        'insert',
        "NEW.employee_name || ' | ' || NEW.month || ' | ' || NEW.amount || ' | ' || NEW.status",
      ),
    );
    add(
      'audit_monthly_salaries_update',
      'AFTER UPDATE',
      'monthly_salaries',
      _insert(
        'monthly_salaries',
        'CAST(NEW.id AS TEXT)',
        'update',
        "NEW.employee_name || ' | ' || NEW.month || ' | ' || NEW.amount || ' | ' || NEW.status",
      ),
    );
    add(
      'audit_capital_movements_insert',
      'AFTER INSERT',
      'capital_movements',
      _insert(
        'capital_movements',
        'CAST(NEW.id AS TEXT)',
        'insert',
        "NEW.type || ' | amount ' || NEW.amount",
      ),
    );
    add(
      'audit_capital_movements_delete',
      'AFTER DELETE',
      'capital_movements',
      _insert(
        'capital_movements',
        'CAST(OLD.id AS TEXT)',
        'delete',
        "OLD.type || ' | amount ' || OLD.amount",
      ),
    );

    // ---- الشيكات والأقساط والجرد والمجموعات والطاولات ----
    add(
      'audit_postdated_cheques_insert',
      'AFTER INSERT',
      'postdated_cheques',
      _insert(
        'postdated_cheques',
        'CAST(NEW.id AS TEXT)',
        'insert',
        "NEW.party_name || ' | amount ' || NEW.amount || ' | due ' || NEW.due_date",
      ),
    );
    add(
      'audit_customer_installments_insert',
      'AFTER INSERT',
      'customer_installments',
      _insert(
        'customer_installments',
        'CAST(NEW.id AS TEXT)',
        'insert',
        "NEW.customer_name || ' | amount ' || NEW.amount || ' | due ' || NEW.due_date",
      ),
    );
    add(
      'audit_stocktakes_insert',
      'AFTER INSERT',
      'stocktakes',
      _insert('stocktakes', 'CAST(NEW.id AS TEXT)', 'insert', 'NEW.name'),
    );
    add(
      'audit_customer_groups_insert',
      'AFTER INSERT',
      'customer_groups',
      _insert('customer_groups', 'CAST(NEW.id AS TEXT)', 'insert', 'NEW.name'),
    );
    add(
      'audit_restaurant_tables_insert',
      'AFTER INSERT',
      'restaurant_tables',
      _insert(
        'restaurant_tables',
        'CAST(NEW.id AS TEXT)',
        'insert',
        "'table ' || NEW.number",
      ),
    );

    // ---- الملف الطبي: مين فتح أو عدّل ملف أي زيارة، من غير أي نص طبي ----
    for (final action in <String>['insert', 'update', 'delete']) {
      final row = action == 'delete' ? 'OLD' : 'NEW';
      add(
        'audit_medical_records_$action',
        'AFTER ${action.toUpperCase()}',
        'medical_records',
        _insert('medical_records', 'CAST($row.id AS TEXT)', action, "'visit ' || $row.visit_id"),
      );
    }

    return out;
  }

  static final List<String> _statements = _buildStatements();

  static Future<void> ensure(DatabaseExecutor db) async {
    for (final statement in _statements) {
      try {
        await db.execute(statement);
      } catch (_) {
        // الجدول لسه مش موجود (زي جداول المحاسبة اللي تُنشأ أول استخدام) — نتجاهل.
      }
    }
  }
}
