import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart';

import 'secure_kv.dart';

/// بصمة الجهاز اللي الاشتراك بيتربط بيها: SHA-256 لمعرّف ثابت من النظام
/// (ANDROID_ID، identifierForVendor، MachineGuid، machine-id). المعرّف نفسه
/// مش بيطلع من الجهاز، بس البصمة.
class DeviceFingerprint {
  DeviceFingerprint(this._store, {DeviceInfoPlugin? info}) : _info = info ?? DeviceInfoPlugin();

  final SecureKeyValue _store;
  final DeviceInfoPlugin _info;
  static const MethodChannel _android = MethodChannel('pally/library_management/device_id');
  static const String kInstallId = 'install_id';

  String? _cached;

  static String hash(String platform, String id) =>
      sha256.convert(utf8.encode('lm-device-v1|$platform|$id')).toString();

  Future<String> get() async {
    final cached = _cached;
    if (cached != null) return cached;
    String platform = Platform.operatingSystem;
    String? id;
    try {
      if (Platform.isAndroid) {
        id = await _android.invokeMethod<String>('androidId');
      } else if (Platform.isIOS) {
        id = (await _info.iosInfo).identifierForVendor;
      } else if (Platform.isWindows) {
        id = (await _info.windowsInfo).deviceId;
      } else if (Platform.isLinux) {
        id = (await _info.linuxInfo).machineId;
      } else if (Platform.isMacOS) {
        id = (await _info.macOsInfo).systemGUID;
      }
    } catch (_) {
      id = null;
    }
    if (id == null || id.trim().isEmpty) {
      // احتياطي: معرّف عشوائي في التخزين الآمن (بيتغير لو التطبيق اتمسح).
      platform = '$platform-install';
      id = await _store.read(kInstallId);
      if (id == null || id.isEmpty) {
        final rnd = Random.secure();
        id = List<int>.generate(16, (_) => rnd.nextInt(256)).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
        await _store.write(kInstallId, id);
      }
    }
    return _cached = hash(platform, id.trim());
  }
}
