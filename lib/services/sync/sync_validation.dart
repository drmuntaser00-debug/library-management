/// قواعد التحقق الصارمة من صفوف المزامنة القادمة من الأجهزة:
/// أسماء جداول وأعمدة من قائمة بيضاء، أنواع متوقعة، حدود طول، حد لحجم الصف
/// والدفعة، ومنع تسريب/كتابة أسرار المستخدمين.
class SyncLimits {
  SyncLimits._();

  static const int maxPayloadBytes = 2 * 1024 * 1024;
  static const int maxRowsPerPush = 500;
  static const int maxRowJsonChars = 64 * 1024;
  static const int maxTextLength = 2000;
  static const int maxLongTextLength = 10000;
  static const int maxShortLength = 200;
  static const int maxUrlLength = 2048;
}

enum SyncColumnType { integer, real, text, boolInt, date }

class SyncColumnSpec {
  const SyncColumnSpec(
    this.type, {
    this.nullable = true,
    this.maxLength = SyncLimits.maxTextLength,
    this.secret = false,
    this.maxValue,
    this.minValue,
  });

  final SyncColumnType type;
  final bool nullable;
  final int maxLength;
  final bool secret;
  final num? maxValue;
  final num? minValue;
}

class SyncTableSpec {
  const SyncTableSpec({
    required this.name,
    required this.columns,
    this.hasUpdatedAt = true,
    this.hasCreatedAt = true,
    this.hasBranchId = false,
  });

  final String name;
  final Map<String, SyncColumnSpec> columns;
  final bool hasUpdatedAt;
  final bool hasCreatedAt;
  final bool hasBranchId;
}

class SyncRowValidation {
  const SyncRowValidation.ok(this.row)
      : ok = true,
        error = null;

  const SyncRowValidation.fail(this.error)
      : ok = false,
        row = null;

  final bool ok;
  final Map<String, dynamic>? row;
  final String? error;
}

class SyncValidator {
  SyncValidator._();

  static const Set<String> secretColumns = <String>{'password_hash', 'password_salt'};

  static SyncColumnSpec _int({bool nullable = true, num? min, num? max}) =>
      SyncColumnSpec(SyncColumnType.integer, nullable: nullable, minValue: min, maxValue: max);
  static SyncColumnSpec _bool() => const SyncColumnSpec(SyncColumnType.boolInt);
  static SyncColumnSpec _real({bool nullable = true, num? min}) =>
      SyncColumnSpec(SyncColumnType.real, nullable: nullable, minValue: min);
  static SyncColumnSpec _text({
    bool nullable = true,
    int max = SyncLimits.maxTextLength,
  }) =>
      SyncColumnSpec(SyncColumnType.text, nullable: nullable, maxLength: max);
  static SyncColumnSpec _date({bool nullable = true}) =>
      SyncColumnSpec(SyncColumnType.date, nullable: nullable, maxLength: 40);
  static SyncColumnSpec _secret() =>
      const SyncColumnSpec(SyncColumnType.text, maxLength: 500, secret: true);

  static final Map<String, SyncTableSpec> specs = _buildSpecs();

  static bool isTableAllowed(String table) => specs.containsKey(table);

  static SyncTableSpec? specFor(String table) => specs[table];

  static String sanitizeText(String value) {
    return value.replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]'), '');
  }

  /// تحذف الأعمدة غير المعروفة وأسرار المستخدمين من صف قادم من الشبكة.
  static Map<String, dynamic> sanitizeIncomingRow(String table, Map<String, dynamic> row) {
    final spec = specs[table];
    final out = <String, dynamic>{};
    for (final entry in row.entries) {
      final key = entry.key;
      if (key is! String) continue;
      if (secretColumns.contains(key)) continue;
      if (spec != null && !spec.columns.containsKey(key)) continue;
      final value = entry.value;
      out[key] = value is String ? sanitizeText(value) : value;
    }
    return out;
  }

  /// يتحقق من صف واحد ويعيد نسخة منظفة منه أو خطأ.
  static SyncRowValidation validateRow(
    String table,
    Map<String, dynamic> input, {
    bool allowSecrets = false,
    int? forceBranchId,
  }) {
    final spec = specs[table];
    if (spec == null) return const SyncRowValidation.fail('UNKNOWN_TABLE');
    final out = <String, dynamic>{};
    for (final entry in input.entries) {
      final key = entry.key;
      if (key is! String || key.isEmpty) {
        return const SyncRowValidation.fail('INVALID_COLUMN_NAME');
      }
      final column = spec.columns[key];
      if (column == null) {
        return SyncRowValidation.fail('UNKNOWN_COLUMN:$key');
      }
      if (column.secret && !allowSecrets) {
        return SyncRowValidation.fail('FORBIDDEN_COLUMN:$key');
      }
      final value = entry.value;
      if (value == null) {
        if (!column.nullable) return SyncRowValidation.fail('NULL_COLUMN:$key');
        out[key] = null;
        continue;
      }
      switch (column.type) {
        case SyncColumnType.integer:
          if (value is int) {
            out[key] = value;
          } else if (value is num && value == value.roundToDouble()) {
            out[key] = value.toInt();
          } else {
            return SyncRowValidation.fail('INVALID_INT:$key');
          }
          break;
        case SyncColumnType.boolInt:
          if (value is bool) {
            out[key] = value ? 1 : 0;
          } else if (value is int && (value == 0 || value == 1)) {
            out[key] = value;
          } else {
            return SyncRowValidation.fail('INVALID_BOOL:$key');
          }
          break;
        case SyncColumnType.real:
          if (value is num) {
            out[key] = value.toDouble();
          } else {
            return SyncRowValidation.fail('INVALID_NUMBER:$key');
          }
          break;
        case SyncColumnType.text:
          if (value is! String) return SyncRowValidation.fail('INVALID_TEXT:$key');
          final cleaned = sanitizeText(value);
          if (cleaned.length > column.maxLength) {
            return SyncRowValidation.fail('TOO_LONG:$key');
          }
          out[key] = cleaned;
          break;
        case SyncColumnType.date:
          if (value is! String) return SyncRowValidation.fail('INVALID_DATE:$key');
          final cleaned = sanitizeText(value).trim();
          if (cleaned.isEmpty) {
            if (!column.nullable) return SyncRowValidation.fail('INVALID_DATE:$key');
            out[key] = null;
            break;
          }
          if (cleaned.length > column.maxLength || DateTime.tryParse(cleaned) == null) {
            return SyncRowValidation.fail('INVALID_DATE:$key');
          }
          out[key] = cleaned;
          break;
      }
      if (key == 'id') {
        final idValue = out[key];
        if (idValue is! int || idValue <= 0) {
          return const SyncRowValidation.fail('INVALID_ID');
        }
      }
      final min = column.minValue;
      final max = column.maxValue;
      if (min != null && out[key] is num && (out[key] as num) < min) {
        return SyncRowValidation.fail('OUT_OF_RANGE:$key');
      }
      if (max != null && out[key] is num && (out[key] as num) > max) {
        return SyncRowValidation.fail('OUT_OF_RANGE:$key');
      }
    }
    final id = out['id'];
    if (id is! int || id <= 0) {
      return const SyncRowValidation.fail('INVALID_ID');
    }
    if (spec.hasUpdatedAt) {
      if (out['updated_at'] is! String) {
        return const SyncRowValidation.fail('MISSING_UPDATED_AT');
      }
    } else if (spec.hasCreatedAt) {
      if (out['created_at'] is! String) {
        return const SyncRowValidation.fail('MISSING_CREATED_AT');
      }
    }
    if (forceBranchId != null && spec.hasBranchId) {
      out['branch_id'] = forceBranchId;
    }
    final size = out.toString().length;
    if (size > SyncLimits.maxRowJsonChars) {
      return const SyncRowValidation.fail('ROW_TOO_LARGE');
    }
    return SyncRowValidation.ok(out);
  }

  static SyncRowValidation validateChange(
    dynamic raw, {
    bool allowSecrets = false,
    int? forceBranchId,
  }) {
    if (raw is! Map) return const SyncRowValidation.fail('INVALID_CHANGE');
    final table = raw['table']?.toString() ?? '';
    final rowRaw = raw['row'];
    if (!isTableAllowed(table)) return const SyncRowValidation.fail('UNKNOWN_TABLE');
    if (rowRaw is! Map) return const SyncRowValidation.fail('INVALID_ROW');
    final row = <String, dynamic>{
      for (final entry in rowRaw.entries) '${entry.key}': entry.value,
    };
    return validateRow(table, row, allowSecrets: allowSecrets, forceBranchId: forceBranchId);
  }

  static Map<String, SyncTableSpec> _buildSpecs() {
    final tables = <SyncTableSpec>[];

    tables.add(SyncTableSpec(
      name: 'branches',
      columns: {
        'user_id': _int(min: 1),
        'user_name': _text(max: 200),
        'id': _int(nullable: false, min: 1),
        'name': _text(nullable: false, max: 300),
        'code': _text(max: 60),
        'address': _text(max: 500),
        'phone': _text(max: 60),
        'is_active': _bool(),
        'created_at': _date(nullable: false),
        'updated_at': _date(nullable: false),
        'deleted_at': _date(),
      },
    ));

    tables.add(SyncTableSpec(
      name: 'subscription_plans',
      columns: {
        'id': _int(nullable: false, min: 1),
        'code': _text(nullable: false, max: 80),
        'name': _text(nullable: false, max: 200),
        'name_ar': _text(nullable: false, max: 200),
        'price': _real(min: 0),
        'duration_days': _int(min: 1),
        'max_users': _int(min: 0),
        'max_subscribers': _int(min: 0),
        'max_products': _int(min: 0),
        'features': _text(max: SyncLimits.maxLongTextLength),
        'is_active': _bool(),
        'created_at': _date(nullable: false),
        'updated_at': _date(nullable: false),
      },
    ));

    tables.add(SyncTableSpec(
      name: 'users',
      columns: {
        'user_id': _int(min: 1),
        'user_name': _text(max: 200),
        'id': _int(nullable: false, min: 1),
        'username': _text(nullable: false, max: 100),
        'email': _text(max: 320),
        'full_name': _text(max: 200),
        'phone': _text(max: 60),
        'password_hash': _secret(),
        'password_salt': _secret(),
        'role': _text(nullable: false, max: 40),
        'job_title': _text(max: 120),
        'branch_id': _int(min: 1),
        'allowed_screens': _text(max: 4000),
        'is_active': _bool(),
        'created_at': _date(nullable: false),
        'updated_at': _date(nullable: false),
        'deleted_at': _date(),
      },
      hasBranchId: true,
    ));

    tables.add(SyncTableSpec(
      name: 'employees',
      columns: {
        'user_id': _int(min: 1),
        'user_name': _text(max: 200),
        'id': _int(nullable: false, min: 1),
        'user_id': _int(min: 1),
        'name': _text(nullable: false, max: 300),
        'email': _text(max: 320),
        'phone': _text(max: 60),
        'position': _text(max: 120),
        'salary': _real(min: 0),
        'is_active': _bool(),
        'hire_date': _date(),
        'notes': _text(max: SyncLimits.maxLongTextLength),
        'branch_id': _int(min: 1),
        'created_at': _date(nullable: false),
        'updated_at': _date(nullable: false),
        'deleted_at': _date(),
      },
      hasBranchId: true,
    ));

    tables.add(SyncTableSpec(
      name: 'subscribers',
      columns: {
        'user_id': _int(min: 1),
        'user_name': _text(max: 200),
        'id': _int(nullable: false, min: 1),
        'name': _text(nullable: false, max: 300),
        'phone': _text(max: 60),
        'notes': _text(max: SyncLimits.maxLongTextLength),
        'status': _text(max: 40),
        'plan_id': _int(min: 1),
        'subscription_type': _text(max: 80),
        'subscription_amount': _real(min: 0),
        'registration_date': _date(nullable: false),
        'end_date': _date(),
        'debts': _real(),
        'last_payment_date': _date(),
        'branch_id': _int(min: 1),
        'loyalty_points': _real(),
        'group_id': _int(min: 1),
        'created_at': _date(nullable: false),
        'updated_at': _date(nullable: false),
        'deleted_at': _date(),
      },
      hasBranchId: true,
    ));

    tables.add(SyncTableSpec(
      name: 'subscriptions',
      columns: {
        'user_id': _int(min: 1),
        'user_name': _text(max: 200),
        'id': _int(nullable: false, min: 1),
        'subscriber_id': _int(nullable: false, min: 1),
        'plan_id': _int(min: 1),
        'type': _text(max: 80),
        'amount': _real(min: 0),
        'start_date': _date(nullable: false),
        'end_date': _date(nullable: false),
        'is_paid': _bool(),
        'notes': _text(max: SyncLimits.maxLongTextLength),
        'created_at': _date(nullable: false),
        'updated_at': _date(nullable: false),
        'deleted_at': _date(),
      },
    ));

    tables.add(SyncTableSpec(
      name: 'products',
      columns: {
        'user_id': _int(min: 1),
        'user_name': _text(max: 200),
        'id': _int(nullable: false, min: 1),
        'name': _text(nullable: false, max: 300),
        'barcode': _text(max: 120),
        'category': _text(max: 160),
        'buy_price': _real(min: 0),
        'sell_price': _real(min: 0),
        'stock': _real(),
        'min_stock': _real(),
        'unit': _text(max: 80),
        'description': _text(max: SyncLimits.maxLongTextLength),
        'branch_id': _int(min: 1),
        'image_url': _text(max: SyncLimits.maxUrlLength),
        'tax_exempt': _bool(),
        'shelf_code': _text(max: 80),
        'generic_name': _text(max: 300),
        'dosage_form': _text(max: 80),
        'strength': _text(max: 80),
        'kitchen_station': _text(max: 80),
        'service_kind': _text(max: 80),
        'online_visible': _bool(),
        'requires_prescription': _bool(),
        'created_at': _date(nullable: false),
        'updated_at': _date(nullable: false),
        'deleted_at': _date(),
      },
      hasBranchId: true,
    ));

    tables.add(SyncTableSpec(
      name: 'product_stock',
      columns: {
        'id': _int(nullable: false, min: 1),
        'product_id': _int(nullable: false, min: 1),
        'branch_id': _int(nullable: false, min: 1),
        'quantity': _real(),
        'updated_at': _date(nullable: false),
      },
      hasUpdatedAt: true,
      hasCreatedAt: false,
      hasBranchId: true,
    ));

    tables.add(SyncTableSpec(
      name: 'product_batches',
      columns: {
        'id': _int(nullable: false, min: 1),
        'product_id': _int(nullable: false, min: 1),
        'branch_id': _int(min: 1),
        'batch_no': _text(max: 120),
        'expiry_date': _date(),
        'quantity': _real(),
        'created_at': _date(nullable: false),
        'updated_at': _date(nullable: false),
      },
      hasBranchId: true,
    ));

    tables.add(SyncTableSpec(
      name: 'restaurant_tables',
      columns: {
        'user_id': _int(min: 1),
        'user_name': _text(max: 200),
        'id': _int(nullable: false, min: 1),
        'branch_id': _int(min: 1),
        'number': _text(nullable: false, max: 40),
        'name': _text(max: 160),
        'capacity': _int(min: 0),
        'status': _text(max: 40),
        'created_at': _date(nullable: false),
        'updated_at': _date(nullable: false),
        'deleted_at': _date(),
      },
      hasBranchId: true,
    ));

    tables.add(SyncTableSpec(
      name: 'inventory_movements',
      columns: {
        'user_id': _int(min: 1),
        'user_name': _text(max: 200),
        'id': _int(nullable: false, min: 1),
        'product_id': _int(nullable: false, min: 1),
        'type': _text(nullable: false, max: 60),
        'quantity': _real(),
        'old_stock': _real(),
        'new_stock': _real(),
        'cost': _real(),
        'notes': _text(max: SyncLimits.maxLongTextLength),
        'branch_id': _int(min: 1),
        'created_at': _date(nullable: false),
      },
      hasUpdatedAt: false,
      hasCreatedAt: true,
      hasBranchId: true,
    ));

    tables.add(SyncTableSpec(
      name: 'sales',
      columns: {
        'user_id': _int(min: 1),
        'user_name': _text(max: 200),
        'id': _int(nullable: false, min: 1),
        'invoice_number': _text(nullable: false, max: 100),
        'subscriber_id': _int(min: 1),
        'customer_name': _text(max: 300),
        'subtotal': _real(),
        'discount': _real(),
        'tax_amount': _real(),
        'total_amount': _real(),
        'paid_amount': _real(),
        'remaining_amount': _real(),
        'payment_method': _text(max: 60),
        'status': _text(max: 40),
        'table_id': _int(min: 1),
        'order_type': _text(max: 40),
        'order_status': _text(max: 40),
        'notes': _text(max: SyncLimits.maxLongTextLength),
        'sale_date': _date(nullable: false),
        'branch_id': _int(min: 1),
        'idempotency_key': _text(max: 160),
        'tendered_amount': _real(),
        'change_amount': _real(),
        'delivery_address': _text(max: 500),
        'delivery_phone': _text(max: 60),
        'delivery_driver': _text(max: 200),
        'delivery_fee': _real(min: 0),
        'created_at': _date(nullable: false),
        'updated_at': _date(nullable: false),
        'deleted_at': _date(),
      },
      hasBranchId: true,
    ));

    tables.add(SyncTableSpec(
      name: 'sale_items',
      columns: {
        'id': _int(nullable: false, min: 1),
        'sale_id': _int(nullable: false, min: 1),
        'product_id': _int(min: 1),
        'product_name': _text(nullable: false, max: 300),
        'quantity': _real(),
        'unit_price': _real(),
        'total': _real(),
        'discount': _real(),
        'discount_percent': _real(),
        'kitchen_status': _text(max: 40),
        'kitchen_station': _text(max: 80),
        'item_note': _text(max: 500),
        'created_at': _date(nullable: false),
      },
      hasUpdatedAt: false,
      hasCreatedAt: true,
    ));

    tables.add(SyncTableSpec(
      name: 'payments',
      columns: {
        'user_id': _int(min: 1),
        'user_name': _text(max: 200),
        'id': _int(nullable: false, min: 1),
        'subscriber_id': _int(min: 1),
        'sale_id': _int(min: 1),
        'type': _text(nullable: false, max: 60),
        'amount': _real(),
        'payment_method': _text(max: 60),
        'previous_debt': _real(),
        'new_debt': _real(),
        'notes': _text(max: SyncLimits.maxLongTextLength),
        'paid_at': _date(nullable: false),
        'created_at': _date(nullable: false),
      },
      hasUpdatedAt: false,
      hasCreatedAt: true,
    ));

    tables.add(SyncTableSpec(
      name: 'debts',
      columns: {
        'user_id': _int(min: 1),
        'user_name': _text(max: 200),
        'id': _int(nullable: false, min: 1),
        'subscriber_id': _int(nullable: false, min: 1),
        'sale_id': _int(min: 1),
        'type': _text(max: 60),
        'amount': _real(),
        'balance_after': _real(),
        'notes': _text(max: SyncLimits.maxLongTextLength),
        'created_at': _date(nullable: false),
        'updated_at': _date(nullable: false),
        'deleted_at': _date(),
      },
      hasBranchId: false,
    ));

    // ---- وحدات الأنشطة الخدمية والعيادة (الإصدار 13 و14) ----
    tables.add(SyncTableSpec(
      name: 'appointments',
      columns: {
        'id': _int(nullable: false, min: 1),
        'branch_id': _int(min: 1),
        'subscriber_id': _int(min: 1),
        'customer_name': _text(nullable: false, max: 300),
        'customer_phone': _text(max: 300),
        'employee_id': _int(min: 1),
        'employee_name': _text(max: 300),
        'service_name': _text(nullable: false, max: 300),
        'price': _real(min: 0),
        'start_at': _date(nullable: false),
        'end_at': _date(nullable: false),
        'status': _text(nullable: false, max: 300),
        'source': _text(nullable: false, max: 300),
        'sale_id': _int(min: 1),
        'notes': _text(max: SyncLimits.maxLongTextLength),
        'user_id': _int(min: 1),
        'user_name': _text(max: 300),
        'created_at': _date(nullable: false),
        'updated_at': _date(nullable: false),
        'deleted_at': _date(),
        'reminded_at': _date(),
      },
      hasBranchId: true,
    ));

    tables.add(SyncTableSpec(
      name: 'work_orders',
      columns: {
        'id': _int(nullable: false, min: 1),
        'branch_id': _int(min: 1),
        'order_no': _text(nullable: false, max: 300),
        'subscriber_id': _int(min: 1),
        'customer_name': _text(nullable: false, max: 300),
        'customer_phone': _text(max: 300),
        'vehicle_plate': _text(max: 300),
        'vehicle_model': _text(max: 300),
        'odometer': _int(min: 0),
        'complaint': _text(max: SyncLimits.maxLongTextLength),
        'technician_id': _int(min: 1),
        'technician_name': _text(max: 300),
        'status': _text(nullable: false, max: 300),
        'labor_rate': _real(min: 0),
        'opened_at': _date(nullable: false),
        'delivered_at': _date(),
        'sale_id': _int(min: 1),
        'comeback_of': _int(min: 1),
        'notes': _text(max: SyncLimits.maxLongTextLength),
        'user_id': _int(min: 1),
        'user_name': _text(max: 300),
        'created_at': _date(nullable: false),
        'updated_at': _date(nullable: false),
        'deleted_at': _date(),
      },
      hasBranchId: true,
    ));

    tables.add(SyncTableSpec(
      name: 'work_order_items',
      columns: {
        'id': _int(nullable: false, min: 1),
        'work_order_id': _int(nullable: false, min: 1),
        'kind': _text(nullable: false, max: 300),
        'product_id': _int(min: 1),
        'description': _text(max: SyncLimits.maxLongTextLength),
        'quantity': _real(min: 0),
        'unit_price': _real(min: 0),
        'unit_cost': _real(min: 0),
        'created_at': _date(nullable: false),
        'updated_at': _date(nullable: false),
      },
    ));

    tables.add(SyncTableSpec(
      name: 'hotel_rooms',
      columns: {
        'id': _int(nullable: false, min: 1),
        'branch_id': _int(min: 1),
        'number': _text(nullable: false, max: 300),
        'room_type': _text(max: 300),
        'rate': _real(min: 0),
        'capacity': _int(nullable: false, min: 0),
        'status': _text(nullable: false, max: 300),
        'notes': _text(max: SyncLimits.maxLongTextLength),
        'created_at': _date(nullable: false),
        'updated_at': _date(nullable: false),
        'deleted_at': _date(),
      },
      hasBranchId: true,
    ));

    tables.add(SyncTableSpec(
      name: 'room_bookings',
      columns: {
        'id': _int(nullable: false, min: 1),
        'branch_id': _int(min: 1),
        'room_id': _int(nullable: false, min: 1),
        'subscriber_id': _int(min: 1),
        'guest_name': _text(nullable: false, max: 300),
        'guest_phone': _text(max: 300),
        'guests': _int(nullable: false, min: 0),
        'check_in': _date(nullable: false),
        'check_out': _date(nullable: false),
        'rate': _real(min: 0),
        'status': _text(nullable: false, max: 300),
        'source': _text(nullable: false, max: 300),
        'sale_id': _int(min: 1),
        'notes': _text(max: SyncLimits.maxLongTextLength),
        'user_id': _int(min: 1),
        'user_name': _text(max: 300),
        'created_at': _date(nullable: false),
        'updated_at': _date(nullable: false),
        'deleted_at': _date(),
      },
      hasBranchId: true,
    ));

    tables.add(SyncTableSpec(
      name: 'clinic_visits',
      columns: {
        'id': _int(nullable: false, min: 1),
        'branch_id': _int(min: 1),
        'ticket': _int(nullable: false, min: 0),
        'visit_day': _text(nullable: false, max: 20),
        'subscriber_id': _int(min: 1),
        'patient_name': _text(nullable: false, max: 300),
        'patient_phone': _text(max: 300),
        'doctor_id': _int(min: 1),
        'doctor_name': _text(max: 300),
        'appointment_id': _int(min: 1),
        'booked_at': _date(),
        'arrived_at': _date(nullable: false),
        'station': _text(nullable: false, max: 300),
        'state': _text(nullable: false, max: 300),
        'station_since': _text(nullable: false, max: 300),
        'urgent': _bool(),
        'is_return': _bool(),
        'results_to_doctor': _bool(),
        'consult_fee': _real(min: 0),
        'sale_id': _int(min: 1),
        'finished_at': _date(),
        'visit_type': _text(max: 40),
        'source': _text(max: 40),
        'called_at': _date(),
        'called_by': _text(max: 300),
        'disposition': _text(max: 40),
        'referral_to': _text(max: 300),
        'referral_note': _text(max: SyncLimits.maxLongTextLength),
        'external_lab': _text(max: 300),
        'bed_label': _text(max: 80),
        'bed_rate': _real(min: 0),
        'admitted_at': _date(),
        'discharged_at': _date(),
        'user_id': _int(min: 1),
        'user_name': _text(max: 300),
        'created_at': _date(nullable: false),
        'updated_at': _date(nullable: false),
        'deleted_at': _date(),
      },
      hasBranchId: true,
    ));

    tables.add(SyncTableSpec(
      name: 'doctor_profiles',
      columns: {
        'id': _int(nullable: false, min: 1),
        'user_id': _int(nullable: false, min: 1),
        'display_name': _text(nullable: false, max: 300),
        'specialty': _text(max: 200),
        'room': _text(max: 80),
        'shift_start': _text(max: 10),
        'shift_end': _text(max: 10),
        'work_days': _text(max: 40),
        'consult_fee': _real(min: 0),
        'followup_fee': _real(min: 0),
        'checked_in_at': _date(),
        'checked_out_at': _date(),
        'is_active': _bool(),
        'created_at': _date(nullable: false),
        'updated_at': _date(nullable: false),
        'deleted_at': _date(),
      },
    ));

    tables.add(SyncTableSpec(
      name: 'patient_profiles',
      columns: {
        'id': _int(nullable: false, min: 1),
        'subscriber_id': _int(nullable: false, min: 1),
        'file_no': _text(nullable: false, max: 60),
        'gender': _text(max: 20),
        'birth_date': _text(max: 20),
        'source': _text(max: 40),
        'address': _text(max: 500),
        'created_at': _date(nullable: false),
        'updated_at': _date(nullable: false),
        'deleted_at': _date(),
      },
    ));

    tables.add(SyncTableSpec(
      name: 'product_recipes',
      columns: {
        'id': _int(nullable: false, min: 1),
        'product_id': _int(nullable: false, min: 1),
        'ingredient_id': _int(nullable: false, min: 1),
        'quantity': _real(min: 0),
        'created_at': _date(nullable: false),
        'updated_at': _date(nullable: false),
        'deleted_at': _date(),
      },
    ));

    tables.add(SyncTableSpec(
      name: 'medical_records',
      columns: {
        'id': _int(nullable: false, min: 1),
        'visit_id': _int(nullable: false, min: 1),
        'subscriber_id': _int(min: 1),
        'doctor_id': _int(min: 1),
        'doctor_name': _text(max: 300),
        'complaint': _text(max: SyncLimits.maxLongTextLength),
        'diagnosis': _text(max: SyncLimits.maxLongTextLength),
        'notes': _text(max: SyncLimits.maxLongTextLength),
        'vitals': _text(max: SyncLimits.maxLongTextLength),
        'user_id': _int(min: 1),
        'user_name': _text(max: 300),
        'created_at': _date(nullable: false),
        'updated_at': _date(nullable: false),
        'deleted_at': _date(),
      },
    ));

    tables.add(SyncTableSpec(
      name: 'prescription_items',
      columns: {
        'id': _int(nullable: false, min: 1),
        'visit_id': _int(nullable: false, min: 1),
        'product_id': _int(min: 1),
        'drug_name': _text(nullable: false, max: 300),
        'dose': _text(max: 300),
        'frequency': _text(max: 300),
        'duration': _text(max: 300),
        'quantity': _real(min: 0),
        'instructions': _text(max: SyncLimits.maxLongTextLength),
        'dispensed_qty': _real(min: 0),
        'dispensed_at': _date(),
        'created_at': _date(nullable: false),
        'updated_at': _date(nullable: false),
        'deleted_at': _date(),
      },
    ));

    tables.add(SyncTableSpec(
      name: 'lab_orders',
      columns: {
        'id': _int(nullable: false, min: 1),
        'visit_id': _int(nullable: false, min: 1),
        'product_id': _int(min: 1),
        'test_name': _text(nullable: false, max: 300),
        'price': _real(min: 0),
        'result': _text(max: SyncLimits.maxLongTextLength),
        'result_at': _date(),
        'printed_at': _date(),
        'created_at': _date(nullable: false),
        'updated_at': _date(nullable: false),
        'deleted_at': _date(),
      },
    ));

    return <String, SyncTableSpec>{
      for (final table in tables) table.name: table,
    };
  }
}
