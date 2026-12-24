import '../utils/type_parsers.dart';

/// تعريف تقرير مخصص (منشئ التقارير).
class ReportDefinition {
  const ReportDefinition({
    this.id,
    required this.name,
    this.source = 'sales',
    this.columns = const <String>[],
    this.groupBy,
    this.dateFrom,
    this.dateTo,
    required this.createdAt,
    required this.updatedAt,
  });

  final int? id;
  final String name;

  /// sales | products | subscribers
  final String source;
  final List<String> columns;

  /// '' بدون تجميع، أو day / month / payment_method / category / status
  final String? groupBy;
  final DateTime? dateFrom;
  final DateTime? dateTo;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory ReportDefinition.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    final rawColumns = (map['columns'] as String?) ?? '';
    return ReportDefinition(
      id: parseIntOrNull(map['id']),
      name: (map['name'] as String?) ?? '',
      source: (map['source'] as String?) ?? 'sales',
      columns: rawColumns
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(),
      groupBy: map['group_by'] as String?,
      dateFrom: parseDate(map['date_from']),
      dateTo: parseDate(map['date_to']),
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        if (id != null) 'id': id,
        'name': name,
        'source': source,
        'columns': columns.join(','),
        'group_by': groupBy,
        'date_from': isoOrNull(dateFrom),
        'date_to': isoOrNull(dateTo),
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };

  ReportDefinition copyWith({
    String? name,
    String? source,
    List<String>? columns,
    String? groupBy,
    DateTime? dateFrom,
    DateTime? dateTo,
    DateTime? updatedAt,
  }) {
    return ReportDefinition(
      id: id,
      name: name ?? this.name,
      source: source ?? this.source,
      columns: columns ?? this.columns,
      groupBy: groupBy ?? this.groupBy,
      dateFrom: dateFrom ?? this.dateFrom,
      dateTo: dateTo ?? this.dateTo,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
