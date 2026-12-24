import 'dart:math';

import '../../models/user.dart';

/// جلسة دخول مستخدم على مركز البيانات بعد التحقق من كلمة المرور.
class HubSession {
  const HubSession({
    required this.token,
    required this.userId,
    required this.username,
    required this.role,
    required this.fullName,
    this.jobTitle,
    required this.expiresAt,
  });

  final String token;
  final int? userId;
  final String username;
  final UserRole role;
  final String fullName;
  final String? jobTitle;
  final DateTime expiresAt;

  bool isExpired(DateTime now) => !now.isBefore(expiresAt);
}

/// مخزن جلسات قصيرة العمر في ذاكرة المركز (تنتهي تلقائياً بعد المدة أو بعد إعادة تشغيل المركز).
class HubSessionStore {
  HubSessionStore({this.ttl = const Duration(hours: 12), Random? random})
      : _random = random ?? Random.secure();

  final Duration ttl;
  final Random _random;
  final Map<String, HubSession> _sessions = <String, HubSession>{};

  int get length => _sessions.length;

  String issue({
    required int? userId,
    required String username,
    required UserRole role,
    String fullName = '',
    String? jobTitle,
    DateTime? now,
  }) {
    final at = now ?? DateTime.now();
    final buffer = StringBuffer();
    for (var i = 0; i < 16; i++) {
      buffer.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    final token = buffer.toString();
    _sessions[token] = HubSession(
      token: token,
      userId: userId,
      username: username,
      role: role,
      fullName: fullName,
      jobTitle: jobTitle,
      expiresAt: at.add(ttl),
    );
    return token;
  }

  HubSession? resolve(String token, {DateTime? now}) {
    final session = _sessions[token];
    if (session == null) return null;
    if (session.isExpired(now ?? DateTime.now())) {
      _sessions.remove(token);
      return null;
    }
    return session;
  }

  void revoke(String token) {
    _sessions.remove(token);
  }

  void clear() => _sessions.clear();
}
