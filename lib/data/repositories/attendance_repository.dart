import 'package:sqflite/sqflite.dart';

import '../database/app_database.dart';

/// سجل حضور موظف (دخول/خروج) مع بصمة الجهاز اللي سجّل الحركة.
class AttendanceRecord {
  const AttendanceRecord({
    this.id,
    this.userId,
    this.username,
    required this.userName,
    required this.type,
    required this.method,
    required this.at,
    this.notes,
    this.deviceId,
    this.deviceName,
    this.deviceModel,
    this.ip,
    this.siteId,
    this.flagged = false,
    this.flagNote,
  });

  final int? id;
  final int? userId;
  final String? username;
  final String userName;
  final String type;
  final String method;
  final DateTime at;
  final String? notes;
  final String? deviceId;
  final String? deviceName;
  final String? deviceModel;
  final String? ip;
  final String? siteId;
  final bool flagged;
  final String? flagNote;

  bool get isCheckIn => type == 'check_in';

  factory AttendanceRecord.fromMap(Map<String, dynamic> map) => AttendanceRecord(
        id: map['id'] as int?,
        userId: map['user_id'] as int?,
        username: map['username'] as String?,
        userName: (map['user_name'] as String?) ?? '',
        type: (map['type'] as String?) ?? 'check_in',
        method: (map['method'] as String?) ?? 'manual',
        at: DateTime.tryParse((map['at'] as String?) ?? '') ?? DateTime.now(),
        notes: map['notes'] as String?,
        deviceId: map['device_id'] as String?,
        deviceName: map['device_name'] as String?,
        deviceModel: map['device_model'] as String?,
        ip: map['ip'] as String?,
        siteId: map['site_id'] as String?,
        flagged: (map['flagged'] as int? ?? 0) == 1,
        flagNote: map['flag_note'] as String?,
      );
}

class AttendanceRepository {
  AttendanceRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  Future<void> _ensureTable() async {
    await _db.execute('''
      CREATE TABLE IF NOT EXISTS attendance (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER,
        username TEXT,
        user_name TEXT NOT NULL,
        type TEXT NOT NULL,
        method TEXT,
        at TEXT NOT NULL,
        notes TEXT,
        device_id TEXT,
        device_name TEXT,
        device_model TEXT,
        ip TEXT,
        site_id TEXT,
        flagged INTEGER DEFAULT 0,
        flag_note TEXT,
        created_at TEXT NOT NULL
      )
    ''');
    final columns = await _db.rawQuery('PRAGMA table_info(attendance)');
    final existing = columns.map((row) => '${row['name']}').toSet();
    const additions = <String, String>{
      'username': 'TEXT',
      'device_id': 'TEXT',
      'device_name': 'TEXT',
      'device_model': 'TEXT',
      'ip': 'TEXT',
      'site_id': 'TEXT',
      'flagged': 'INTEGER DEFAULT 0',
      'flag_note': 'TEXT',
    };
    for (final entry in additions.entries) {
      if (!existing.contains(entry.key)) {
        await _db.execute('ALTER TABLE attendance ADD COLUMN ${entry.key} ${entry.value}');
      }
    }
  }

  Future<int> record({
    int? userId,
    String? username,
    required String userName,
    required String type,
    String method = 'manual',
    String? notes,
    DateTime? at,
    String? deviceId,
    String? deviceName,
    String? deviceModel,
    String? ip,
    String? siteId,
    bool flagged = false,
    String? flagNote,
  }) async {
    await _ensureTable();
    final when = at ?? DateTime.now();
    return _db.insert('attendance', <String, Object?>{
      'user_id': userId,
      'username': username,
      'user_name': userName.trim(),
      'type': type == 'check_out' ? 'check_out' : 'check_in',
      'method': method,
      'at': when.toIso8601String(),
      'notes': notes,
      'device_id': deviceId,
      'device_name': deviceName,
      'device_model': deviceModel,
      'ip': ip,
      'site_id': siteId,
      'flagged': flagged ? 1 : 0,
      'flag_note': flagNote,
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

  Future<AttendanceRecord?> lastTodayFor({
    int? userId,
    String? username,
    String? userName,
    DateTime? now,
  }) async {
    final reference = now ?? DateTime.now();
    final start = DateTime(reference.year, reference.month, reference.day);
    final end = start.add(const Duration(days: 1));
    final rows = await list(from: start, to: end, limit: 100);
    for (final record in rows) {
      if (userId != null && record.userId == userId) return record;
      if (username != null &&
          username.trim().isNotEmpty &&
          (record.username ?? '').trim() == username.trim()) {
        return record;
      }
      if (userName != null &&
          userName.trim().isNotEmpty &&
          record.userName.trim() == userName.trim()) {
        return record;
      }
    }
    return null;
  }

  Future<int> flagOfflineAfterCheckin({
    required String deviceId,
    required DateTime leftAt,
    Duration window = const Duration(minutes: 5),
  }) async {
    final trimmed = deviceId.trim();
    if (trimmed.isEmpty) return 0;
    await _ensureTable();
    final start = leftAt.subtract(window).toIso8601String();
    final end = leftAt.toIso8601String();
    return _db.update(
      'attendance',
      <String, Object?>{
        'flagged': 1,
        'flag_note': 'device_offline_after_checkin',
      },
      where: "device_id = ? AND type = 'check_in' AND flagged = 0 AND at >= ? AND at <= ?",
      whereArgs: <Object?>[trimmed, start, end],
    );
  }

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
