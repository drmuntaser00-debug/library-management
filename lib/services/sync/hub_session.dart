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
    this.branchId,
    this.deviceId = '',
    this.deviceName = '',
    this.deviceModel = '',
    required this.expiresAt,
  });

  final String token;
  final int? userId;
  final String username;
  final UserRole role;
  final String fullName;
  final String? jobTitle;
  final int? branchId;
  final String deviceId;
  final String deviceName;
  final String deviceModel;
  final DateTime expiresAt;

  bool isExpired(DateTime now) => !now.isBefore(expiresAt);
}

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
    int? branchId,
    String deviceId = '',
    String deviceName = '',
    String deviceModel = '',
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
      branchId: branchId,
      deviceId: deviceId,
      deviceName: deviceName,
      deviceModel: deviceModel,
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

  int revokeForDevice(String deviceId) {
    final trimmed = deviceId.trim();
    if (trimmed.isEmpty) return 0;
    final tokens = _sessions.entries
        .where((entry) => entry.value.deviceId == trimmed)
        .map((entry) => entry.key)
        .toList();
    for (final token in tokens) {
      _sessions.remove(token);
    }
    return tokens.length;
  }

  int revokeForUsername(String username) {
    final name = username.trim().toLowerCase();
    if (name.isEmpty) return 0;
    final tokens = _sessions.entries
        .where((entry) => entry.value.username.trim().toLowerCase() == name)
        .map((entry) => entry.key)
        .toList();
    for (final token in tokens) {
      _sessions.remove(token);
    }
    return tokens.length;
  }

  int countForDevice(String deviceId) {
    final trimmed = deviceId.trim();
    if (trimmed.isEmpty) return 0;
    return _sessions.values.where((session) => session.deviceId == trimmed).length;
  }

  void clear() => _sessions.clear();
}
