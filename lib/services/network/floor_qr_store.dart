import 'dart:convert';

import '../../data/repositories/settings_repository.dart';

/// طابق/شبكة ليها اسم وعنوان سيرفر على شبكتها — بيتولد لها QR ربط.
class FloorQrEntry {
  const FloorQrEntry({required this.name, required this.address});

  final String name;
  final String address;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'address': address,
      };

  static FloorQrEntry? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final name = '${raw['name'] ?? ''}'.trim();
    final address = '${raw['address'] ?? ''}'.trim();
    if (name.isEmpty || address.isEmpty) return null;
    return FloorQrEntry(name: name, address: address);
  }
}

class FloorQrStore {
  FloorQrStore(this._settingsRepository);

  final SettingsRepository _settingsRepository;

  static const String settingKey = 'multi_network_floors_v1';

  Future<List<FloorQrEntry>> load() async {
    try {
      final raw = await _settingsRepository.getString(settingKey, fallback: '');
      if (raw.trim().isEmpty) return <FloorQrEntry>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <FloorQrEntry>[];
      final out = <FloorQrEntry>[];
      for (final item in decoded) {
        final entry = FloorQrEntry.fromJson(item);
        if (entry != null) out.add(entry);
      }
      return out;
    } catch (_) {
      return <FloorQrEntry>[];
    }
  }

  Future<void> save(List<FloorQrEntry> floors) async {
    final list = floors.map((f) => f.toJson()).toList();
    await _settingsRepository.setValue(settingKey, jsonEncode(list));
  }

  Future<List<FloorQrEntry>> add(FloorQrEntry entry) async {
    final floors = await load();
    final key = entry.name.trim().toLowerCase();
    floors.removeWhere((f) => f.name.trim().toLowerCase() == key);
    floors.add(FloorQrEntry(name: entry.name.trim(), address: entry.address.trim()));
    await save(floors);
    return floors;
  }

  Future<List<FloorQrEntry>> remove(String name) async {
    final floors = await load();
    final key = name.trim().toLowerCase();
    floors.removeWhere((f) => f.name.trim().toLowerCase() == key);
    await save(floors);
    return floors;
  }
}
