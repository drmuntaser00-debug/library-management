import 'package:sqflite/sqflite.dart';

import '../database/app_database.dart';

/// سجل حضور موظف (دخول/خروج).
class AttendanceRecord {
  const AttendanceRecord({
    this.id,
    this.userId,
    required this.userName,
    required this.type,
    required this.method,
    required this.at,
    this.notes,
  });

  final int? id;
  final int? userId;
  final String userName;

  /// check_in / check_out
  final String type;

  /// fingerprint / face / pin / manual
  final String method;
  final DateTime at;
  final String? notes;

  bool get isCheckIn => type == 'check_in';

  factory AttendanceRecord.fromMap(Map<String, dynamic> map) => AttendanceRecord(
        id: map['id'] as int?,
        userId: map['user_id'] as int?,
        userName: (map['user_name'] as String?) ?? '',
        type: (map['type'] as String?) ?? 'check_in',
        method: (map['method'] as String?) ?? 'manual',
        at: DateTime.tryParse((map['at'] as String?) ?? '') ?? DateTime.now(),
        notes: map['notes'] as String?,
      );
}

/// الحضور والانصراف محلياً: جدول يُنشأ تلقائياً أول مرة (بدون ترحيل قاعدة البيانات).
class AttendanceRepository {
  AttendanceRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  Future<void> _ensureTable() async {
    await _db.execute('''
      CREATE TABLE IF NOT EXISTS attendance (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER,
        user_name TEXT NOT NULL,
        type TEXT NOT NULL,
        method TEXT,
        at TEXT NOT NULL,
        notes TEXT,
        created_at TEXT NOT NULL
      )
    ''');
  }

  Future<int> record({
    int? userId,
    required String userName,
    required String type,
    String method = 'manual',
    String? notes,
    DateTime? at,
  }) async {
    await _ensureTable();
    final when = at ?? DateTime.now();
    return _db.insert('attendance', <String, Object?>{
      'user_id': userId,
      'user_name': userName.trim(),
      'type': type == 'check_out' ? 'check_out' : 'check_in',
      'method': method,
      'at': when.toIso8601String(),
      'notes': notes,
      'created_at': when.toIso8601String(),
    });
  }

  Future<List<AttendanceRecord>> list({DateTime? from, DateTime? to, int limit = 200}) async {
    await _ensureTable();
    final where = <String>[];
    final args = <Object?>[];
    if (from != null) {
      where.add('at >= ?');
      args.add(from.toIso8601String());
    }
    if (to != null) {
      where.add('at <= ?');
      args.add(to.toIso8601String());
    }
    final rows = await _db.query(
      'attendance',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args,
      orderBy: 'at DESC',
      limit: limit,
    );
    return rows.map(AttendanceRecord.fromMap).toList();
  }

  /// آخر حركة للموظف اليوم (لمعرفة هل هو داخل أم خارج).
  Future<AttendanceRecord?> lastToday(int userId, {DateTime? now}) async {
    final reference = now ?? DateTime.now();
    final start = DateTime(reference.year, reference.month, reference.day);
    final end = start.add(const Duration(days: 1));
    final rows = await list(from: start, to: end, limit: 50);
    for (final record in rows) {
      if (record.userId == userId) return record;
    }
    return null;
  }

  /// ساعات العمل المحسوبة لموظف في يوم (دخول/خروج بالتتابع).
  Future<double> hoursForDay(int userId, {DateTime? now}) async {
    final reference = now ?? DateTime.now();
    final start = DateTime(reference.year, reference.month, reference.day);
    final end = start.add(const Duration(days: 1));
    final rows = (await list(from: start, to: end, limit: 50)).where((r) => r.userId == userId).toList()
      ..sort((a, b) => a.at.compareTo(b.at));
    DateTime? checkIn;
    var total = Duration.zero;
    for (final row in rows) {
      if (row.isCheckIn) {
        checkIn ??= row.at;
      } else if (checkIn != null) {
        total += row.at.difference(checkIn);
        checkIn = null;
      }
    }
    if (checkIn != null) total += reference.difference(checkIn);
    return total.inMinutes / 60.0;
  }
}
