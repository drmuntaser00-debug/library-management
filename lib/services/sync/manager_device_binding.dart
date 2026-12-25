import 'dart:convert';

import '../../data/repositories/settings_repository.dart';

/// ربط حساب المدير بجهاز واحد (غير جهاز السيرفر):
/// أول دخول من جهاز يربط الجهاز تلقائياً، وبعدها أي جهاز تاني بيترفض
/// برمز MANAGER_DEVICE_MISMATCH لحد ما يتعمل «إعادة ربط» من شاشة حساب المدير.
class ManagerDeviceBinding {
  const ManagerDeviceBinding({
    required this.username,
    required this.deviceId,
    this.deviceName = '',
    this.boundAt,
  });

  final String username;
  final String deviceId;
  final String deviceName;
  final DateTime? boundAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'username': username,
        'deviceId': deviceId,
        'deviceName': deviceName,
        'boundAt': boundAt?.toIso8601String() ?? '',
      };

  static ManagerDeviceBinding? fromJson(String username, dynamic raw) {
    if (raw is! Map) return null;
    final deviceId = '${raw['deviceId'] ?? ''}'.trim();
    if (deviceId.isEmpty) return null;
    return ManagerDeviceBinding(
      username: username,
      deviceId: deviceId,
      deviceName: '${raw['deviceName'] ?? ''}'.trim(),
      boundAt: DateTime.tryParse('${raw['boundAt'] ?? ''}'),
    );
  }
}

enum ManagerBindingVerdict { allowed, bound, mismatch, deviceIdRequired }

class ManagerBindingDecision {
  const ManagerBindingDecision(
    this.verdict, {
    this.binding,
    this.code = '',
  });

  final ManagerBindingVerdict verdict;
  final ManagerDeviceBinding? binding;
  final String code;

  bool get allowed =>
      verdict == ManagerBindingVerdict.allowed || verdict == ManagerBindingVerdict.bound;
}

class ManagerDeviceBindingStore {
  ManagerDeviceBindingStore(this._settingsRepository);

  final SettingsRepository _settingsRepository;

  static const String settingKey = 'manager_device_bindings_v1';
  static const String codeMismatch = 'MANAGER_DEVICE_MISMATCH';
  static const String codeDeviceRequired = 'MANAGER_DEVICE_ID_REQUIRED';

  static String _key(String username) => username.trim().toLowerCase();

  /// قرار خالص (بدون تخزين) لاختبار ومقارنة الربط.
  static ManagerBindingDecision evaluate({
    required String username,
    required ManagerDeviceBinding? existing,
    required String deviceId,
    String deviceName = '',
    DateTime? now,
  }) {
    final id = deviceId.trim();
    if (id.isEmpty) {
      return const ManagerBindingDecision(
        ManagerBindingVerdict.deviceIdRequired,
        code: codeDeviceRequired,
      );
    }
    if (existing != null) {
      if (existing.deviceId == id) {
        return ManagerBindingDecision(ManagerBindingVerdict.allowed, binding: existing);
      }
      return ManagerBindingDecision(
        ManagerBindingVerdict.mismatch,
        binding: existing,
        code: codeMismatch,
      );
    }
    return ManagerBindingDecision(
      ManagerBindingVerdict.bound,
      binding: ManagerDeviceBinding(
        username: username.trim(),
        deviceId: id,
        deviceName: deviceName.trim(),
        boundAt: now ?? DateTime.now(),
      ),
    );
  }

  Future<Map<String, dynamic>> _loadRaw() async {
    try {
      final raw = await _settingsRepository.getString(settingKey, fallback: '');
      if (raw.trim().isEmpty) return <String, dynamic>{};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, dynamic>{};
      return <String, dynamic>{
        for (final entry in decoded.entries) '${entry.key}': entry.value,
      };
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  Future<void> _saveRaw(Map<String, dynamic> raw) async {
    await _settingsRepository.setValue(settingKey, jsonEncode(raw));
  }

  Future<Map<String, ManagerDeviceBinding>> loadAll() async {
    final raw = await _loadRaw();
    final out = <String, ManagerDeviceBinding>{};
    raw.forEach((key, value) {
      final binding = ManagerDeviceBinding.fromJson(key, value);
      if (binding != null) out[_key(key)] = binding;
    });
    return out;
  }

  Future<ManagerDeviceBinding?> bindingFor(String username) async {
    final raw = await _loadRaw();
    final key = _key(username);
    if (!raw.containsKey(key)) return null;
    return ManagerDeviceBinding.fromJson(username.trim(), raw[key]);
  }

  Future<ManagerBindingDecision> checkAndBind({
    required String username,
    required String deviceId,
    String deviceName = '',
    DateTime? now,
  }) async {
    final existing = await bindingFor(username);
    final decision = evaluate(
      username: username,
      existing: existing,
      deviceId: deviceId,
      deviceName: deviceName,
      now: now,
    );
    if (decision.verdict == ManagerBindingVerdict.bound && decision.binding != null) {
      final raw = await _loadRaw();
      raw[_key(username)] = decision.binding!.toJson();
      await _saveRaw(raw);
    }
    return decision;
  }

  Future<void> clear(String username) async {
    final raw = await _loadRaw();
    final key = _key(username);
    if (raw.remove(key) != null) {
      await _saveRaw(raw);
    }
  }
}
