import '../utils/type_parsers.dart';

/// وردية موظف مجدولة.
class StaffShift {
  const StaffShift({
    this.id,
    this.employeeId,
    required this.employeeName,
    required this.shiftDate,
    required this.startTime,
    required this.endTime,
    this.roleNote,
    this.status = 'scheduled',
    this.branchId,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  final int? id;
  final int? employeeId;
  final String employeeName;
  final DateTime shiftDate;

  /// بصيغة HH:mm
  final String startTime;
  final String endTime;
  final String? roleNote;

  /// scheduled | done | absent | cancelled
  final String status;
  final int? branchId;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;

  static int _minutes(String value) {
    final parts = value.split(':');
    if (parts.length < 2) return 0;
    final h = int.tryParse(parts[0].trim()) ?? 0;
    final m = int.tryParse(parts[1].trim()) ?? 0;
    return h * 60 + m;
  }

  /// مدة الوردية بالساعات (تدعم الورديات التي تعبر منتصف الليل).
  double get hours {
    var diff = _minutes(endTime) - _minutes(startTime);
    if (diff < 0) diff += 24 * 60;
    return diff / 60.0;
  }

  static bool sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// هل يتداخل موعدان لنفس اليوم؟
  static bool overlaps(StaffShift a, StaffShift b) {
    if (!sameDay(a.shiftDate, b.shiftDate)) return false;
    if (a.status == 'cancelled' || b.status == 'cancelled') return false;
    var aStart = _minutes(a.startTime);
    var aEnd = _minutes(a.endTime);
    var bStart = _minutes(b.startTime);
    var bEnd = _minutes(b.endTime);
    if (aEnd <= aStart) aEnd += 24 * 60;
    if (bEnd <= bStart) bEnd += 24 * 60;
    if (bStart < aStart) {
      final tempStart = aStart;
      final tempEnd = aEnd;
      aStart = bStart;
      aEnd = bEnd;
      bStart = tempStart;
      bEnd = tempEnd;
    }
    return bStart < aEnd;
  }

  factory StaffShift.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return StaffShift(
      id: parseIntOrNull(map['id']),
      employeeId: parseIntOrNull(map['employee_id']),
      employeeName: (map['employee_name'] as String?) ?? '',
      shiftDate: parseDate(map['shift_date']) ?? createdAt,
      startTime: (map['start_time'] as String?) ?? '09:00',
      endTime: (map['end_time'] as String?) ?? '17:00',
      roleNote: map['role_note'] as String?,
      status: (map['status'] as String?) ?? 'scheduled',
      branchId: parseIntOrNull(map['branch_id']),
      notes: map['notes'] as String?,
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        if (id != null) 'id': id,
        'employee_id': employeeId,
        'employee_name': employeeName,
        'shift_date': shiftDate.toIso8601String(),
        'start_time': startTime,
        'end_time': endTime,
        'role_note': roleNote,
        'status': status,
        'branch_id': branchId,
        'notes': notes,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };

  StaffShift copyWith({
    int? employeeId,
    String? employeeName,
    DateTime? shiftDate,
    String? startTime,
    String? endTime,
    String? roleNote,
    String? status,
    int? branchId,
    String? notes,
    DateTime? updatedAt,
  }) {
    return StaffShift(
      id: id,
      employeeId: employeeId ?? this.employeeId,
      employeeName: employeeName ?? this.employeeName,
      shiftDate: shiftDate ?? this.shiftDate,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      roleNote: roleNote ?? this.roleNote,
      status: status ?? this.status,
      branchId: branchId ?? this.branchId,
      notes: notes ?? this.notes,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
