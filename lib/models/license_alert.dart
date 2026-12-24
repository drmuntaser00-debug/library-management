import '../utils/type_parsers.dart';

/// تنبيه انتهاء ترخيص أو عقد (مع مرفق اختياري).
class LicenseAlert {
  const LicenseAlert({
    this.id,
    required this.title,
    this.kind = 'license',
    required this.expiresAt,
    this.remindDays = 30,
    this.attachmentPath,
    this.notes,
    this.status = 'active',
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final int? id;
  final String title;

  /// license | contract
  final String kind;
  final DateTime expiresAt;
  final int remindDays;
  final String? attachmentPath;
  final String? notes;

  /// active | renewed | archived
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  int get daysLeft {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final expiry = DateTime(expiresAt.year, expiresAt.month, expiresAt.day);
    return expiry.difference(today).inDays;
  }

  bool get isExpired => daysLeft < 0;
  bool get isDueSoon => status == 'active' && daysLeft >= 0 && daysLeft <= remindDays;
  bool get needsAttention => status == 'active' && (isExpired || isDueSoon);

  factory LicenseAlert.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return LicenseAlert(
      id: parseIntOrNull(map['id']),
      title: (map['title'] as String?) ?? '',
      kind: (map['kind'] as String?) ?? 'license',
      expiresAt: parseDate(map['expires_at']) ?? createdAt,
      remindDays: parseInteger(map['remind_days'], fallback: 30),
      attachmentPath: map['attachment_path'] as String?,
      notes: map['notes'] as String?,
      status: (map['status'] as String?) ?? 'active',
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
      deletedAt: parseDate(map['deleted_at']),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        if (id != null) 'id': id,
        'title': title,
        'kind': kind,
        'expires_at': expiresAt.toIso8601String(),
        'remind_days': remindDays,
        'attachment_path': attachmentPath,
        'notes': notes,
        'status': status,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
        'deleted_at': isoOrNull(deletedAt),
      };

  LicenseAlert copyWith({
    String? title,
    String? kind,
    DateTime? expiresAt,
    int? remindDays,
    String? attachmentPath,
    String? notes,
    String? status,
    DateTime? updatedAt,
  }) {
    return LicenseAlert(
      id: id,
      title: title ?? this.title,
      kind: kind ?? this.kind,
      expiresAt: expiresAt ?? this.expiresAt,
      remindDays: remindDays ?? this.remindDays,
      attachmentPath: attachmentPath ?? this.attachmentPath,
      notes: notes ?? this.notes,
      status: status ?? this.status,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt,
    );
  }
}
