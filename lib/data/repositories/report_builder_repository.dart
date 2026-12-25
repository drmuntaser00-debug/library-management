import 'package:sqflite/sqflite.dart';

import '../../models/report_definition.dart';
import '../data_exception.dart';
import '../database/app_database.dart';

/// عمود يمكن اختياره في تقرير مخصص (التعبير مسموح فقط من القائمة البيضاء).
class ReportColumn {
  const ReportColumn(this.labelKey, this.expression, {this.numeric = false});
  final String labelKey;
  final String expression;
  final bool numeric;
}

/// مصدر بيانات لتقرير مخصص.
class ReportSource {
  const ReportSource({
    required this.table,
    required this.baseWhere,
    required this.columns,
    required this.groupExpressions,
    this.dateColumn,
  });
  final String table;
  final String baseWhere;
  final Map<String, ReportColumn> columns;
  final Map<String, String> groupExpressions;
  final String? dateColumn;
}

/// المصادر المتاحة للتقارير المخصصة وقوائم أعمدتها.
const Map<String, ReportSource> reportSources = <String, ReportSource>{
  'sales': ReportSource(
    table: 'sales',
    baseWhere: 'deleted_at IS NULL',
    dateColumn: 'sale_date',
    columns: <String, ReportColumn>{
      'invoice_number': ReportColumn('x5_col_invoice', 'invoice_number'),
      'sale_date': ReportColumn('x5_col_date', 'sale_date'),
      'customer_name': ReportColumn('x5_col_customer', 'customer_name'),
      'payment_method': ReportColumn('x5_col_payment', 'payment_method'),
      'total_amount': ReportColumn('x5_col_total', 'total_amount', numeric: true),
      'discount': ReportColumn('x5_col_discount', 'discount', numeric: true),
      'paid_amount': ReportColumn('x5_col_paid', 'paid_amount', numeric: true),
    },
    groupExpressions: <String, String>{
      'day': 'substr(sale_date, 1, 10)',
      'month': 'substr(sale_date, 1, 7)',
      'payment_method': 'payment_method',
    },
  ),
  'products': ReportSource(
    table: 'products',
    baseWhere: 'deleted_at IS NULL',
    dateColumn: null,
    columns: <String, ReportColumn>{
      'name': ReportColumn('x5_col_product', 'name'),
      'barcode': ReportColumn('x5_col_barcode', 'barcode'),
      'category': ReportColumn('x5_col_category', 'category'),
      'unit': ReportColumn('x5_col_unit', 'unit'),
      'stock': ReportColumn('x5_col_stock', 'stock', numeric: true),
      'buy_price': ReportColumn('x5_col_buy', 'buy_price', numeric: true),
      'sell_price': ReportColumn('x5_col_sell', 'sell_price', numeric: true),
    },
    groupExpressions: <String, String>{
      'category': 'category',
    },
  ),
  'subscribers': ReportSource(
    table: 'subscribers',
    baseWhere: 'deleted_at IS NULL',
    dateColumn: 'registration_date',
    columns: <String, ReportColumn>{
      'name': ReportColumn('x5_col_name', 'name'),
      'phone': ReportColumn('x5_col_phone', 'phone'),
      'status': ReportColumn('x5_col_status', 'status'),
      'debts': ReportColumn('x5_col_debts', 'debts', numeric: true),
      'loyalty_points': ReportColumn('x5_col_points', 'loyalty_points', numeric: true),
    },
    groupExpressions: <String, String>{
      'status': 'status',
    },
  ),
};

/// تنفيذ التقارير المخصصة وحفظ تعريفاتها.
class ReportBuilderRepository {
  ReportBuilderRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  Future<List<ReportDefinition>> listDefinitions() async {
    final rows = await _db.query('report_definitions', orderBy: 'updated_at DESC');
    return rows.map(ReportDefinition.fromMap).toList();
  }

  Future<ReportDefinition> saveDefinition(ReportDefinition def) async {
    if (def.name.trim().isEmpty) throw const DataException('err_report_name_required');
    if (def.columns.isEmpty) throw const DataException('err_pick_one_column');
    final now = DateTime.now();
    final updated = def.copyWith(updatedAt: now);
    if (updated.id == null) {
      final data = updated.toMap()..remove('id');
      final id = await _db.insert('report_definitions', data);
      return ReportDefinition.fromMap(<String, dynamic>{...updated.toMap(), 'id': id});
    }
    final data = updated.toMap()
      ..remove('id')
      ..remove('created_at');
    await _db.update('report_definitions', data, where: 'id = ?', whereArgs: <Object?>[updated.id]);
    return updated;
  }

  Future<void> deleteDefinition(int id) async {
    await _db.delete('report_definitions', where: 'id = ?', whereArgs: <Object?>[id]);
  }

  /// تنفيذ التقرير: يرجع العناوين والمفاتيح والصفوف.
  Future<ReportResult> run(ReportDefinition def) async {
    final source = reportSources[def.source];
    if (source == null) throw const DataException('err_report_source_unknown');
    final chosen = def.columns.where(source.columns.containsKey).toList();
    if (chosen.isEmpty) throw const DataException('err_pick_one_column');
    final where = <String>[source.baseWhere];
    final args = <Object?>[];
    if (def.dateFrom != null && source.dateColumn != null) {
      where.add('${source.dateColumn} >= ?');
      args.add(def.dateFrom!.toIso8601String());
    }
    if (def.dateTo != null && source.dateColumn != null) {
      where.add('${source.dateColumn} <= ?');
      args.add('${def.dateTo!.toIso8601String()}~');
    }
    final group = def.groupBy ?? '';
    String groupExpr = '';
    if (group.isNotEmpty) {
      groupExpr = source.groupExpressions[group] ?? '';
      if (groupExpr.isEmpty) throw const DataException('err_grouping_unsupported');
    }
    final select = <String>[];
    final headers = <String>[];
    final keys = <String>[];
    if (groupExpr.isNotEmpty) {
      select.add('$groupExpr AS group_key');
      headers.add('x5_group_label');
      keys.add('group_key');
      for (final key in chosen) {
        final col = source.columns[key]!;
        if (col.numeric) {
          select.add('SUM(${col.expression}) AS $key');
        } else {
          select.add('COUNT(${col.expression}) AS $key');
        }
        headers.add(col.labelKey);
        keys.add(key);
      }
    } else {
      for (final key in chosen) {
        final col = source.columns[key]!;
        select.add('${col.expression} AS $key');
        headers.add(col.labelKey);
        keys.add(key);
      }
    }
    final sql = 'SELECT ${select.join(', ')} FROM ${source.table} '
        'WHERE ${where.join(' AND ')}'
        '${groupExpr.isNotEmpty ? ' GROUP BY group_key ORDER BY group_key ASC' : ''}'
        ' LIMIT 300';
    final rows = await _db.rawQuery(sql, args);
    return ReportResult(headers: headers, keys: keys, rows: rows);
  }
}

/// نتيجة تنفيذ تقرير.
class ReportResult {
  const ReportResult({
    required this.headers,
    required this.keys,
    required this.rows,
  });

  final List<String> headers;
  final List<String> keys;
  final List<Map<String, Object?>> rows;
}
