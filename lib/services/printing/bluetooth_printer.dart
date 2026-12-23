import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart';

import 'ble_payload.dart';

/// جهاز طابعة بلوتوث معروض في إعدادات الطباعة.
class BluetoothPrinterDevice {
  const BluetoothPrinterDevice({required this.name, required this.address});

  final String name;
  final String address;
}

/// نتيجة البحث عن أجهزة بلوتوث: قائمة أجهزة أو كود خطأ.
class BluetoothScanResult {
  const BluetoothScanResult({
    this.devices = const <BluetoothPrinterDevice>[],
    this.errorCode,
  });

  final List<BluetoothPrinterDevice> devices;
  final String? errorCode;

  bool get hasError => errorCode != null;
}

/// يحوّل نتيجة القناة الأصلية (قائمة خرائط) إلى أجهزة.
///
/// مشتركة بين أندرويد (أجهزة SPP المقترنة) وآيفون (أجهزة BLE المكتشفة).
List<BluetoothPrinterDevice> parseBluetoothDevices(dynamic raw) {
  if (raw is! List) return const <BluetoothPrinterDevice>[];
  final devices = <BluetoothPrinterDevice>[];
  for (final item in raw) {
    if (item is Map) {
      final name = (item['name'] as String?)?.trim() ?? '';
      final address = (item['address'] as String?)?.trim() ?? '';
      if (address.isNotEmpty) {
        devices.add(BluetoothPrinterDevice(name: name, address: address));
      }
    }
  }
  return devices;
}

/// توصيل طابعة حرارية بلوتوث عبر قناة أصلية واحدة:
///
/// - أندرويد: بلوتوث كلاسيكي SPP (MainActivity.kt).
/// - آيفون: بلوتوث حديث BLE (AppDelegate.swift) — نفس اسم القناة ونفس الأساليب.
///
/// لو مفيش تنفيذ أصلي (كمبيوتر/ويب) القناة بترجع MissingPluginException
/// وبنعتبرها غير مدعومة.
class BluetoothPrinterConnection {
  const BluetoothPrinterConnection();

  static const MethodChannel _channel =
      MethodChannel('pally/library_management/bluetooth_printer');

  /// على آيفون بنقسّم البيانات بنفسنا ونبعت حزمة حزمة (BLE)؛
  /// على أندرويد الكود الأصلي بيستقبل الرسالة كاملة ويكتبها على الـ Socket.
  bool get usesBleChunking => defaultTargetPlatform == TargetPlatform.iOS;

  Future<bool> isSupported() async {
    try {
      final result = await _channel.invokeMethod<bool>('isSupported');
      return result ?? false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// بحث عن الطابعات. على آيفون بيتم مسح BLE لمدة قصيرة (حوالي 5 ثوانٍ).
  Future<BluetoothScanResult> scanDevices() async {
    try {
      final result = await _channel.invokeMethod<dynamic>('listDevices');
      return BluetoothScanResult(devices: parseBluetoothDevices(result));
    } on MissingPluginException {
      return const BluetoothScanResult(errorCode: 'BLUETOOTH_UNSUPPORTED');
    } on PlatformException catch (error) {
      return BluetoothScanResult(errorCode: _codeOf(error));
    } catch (_) {
      return const BluetoothScanResult(errorCode: 'BLUETOOTH_FAILED');
    }
  }

  /// قائمة الأجهزة فقط (متوافقة مع واجهة شاشة الإعدادات الحالية).
  Future<List<BluetoothPrinterDevice>> listDevices() async {
    final result = await scanDevices();
    return result.devices;
  }

  /// يرجع null عند النجاح أو كود خطأ.
  Future<String?> connect(String address) async {
    try {
      final ok = await _channel.invokeMethod<bool>(
        'connect',
        <String, Object>{'address': address},
      );
      return (ok ?? false) ? null : 'BLUETOOTH_FAILED';
    } on MissingPluginException {
      return 'BLUETOOTH_UNSUPPORTED';
    } on PlatformException catch (error) {
      return _codeOf(error);
    } catch (_) {
      return 'BLUETOOTH_FAILED';
    }
  }

  /// إرسال بيانات ESC/POS خام. يرجع null عند النجاح أو كود خطأ.
  Future<String?> writeBytes(List<int> bytes) async {
    if (!usesBleChunking) {
      return _writeOnce(bytes);
    }
    final maxLength = await _iosMaxWriteLength();
    final chunkSize = normalizeBleChunkSize(maxLength);
    for (final chunk in chunkBlePayload(bytes, chunkSize)) {
      final error = await _writeOnce(chunk);
      if (error != null) return error;
      await Future<void>.delayed(bleChunkDelay);
    }
    // مهلة صغيرة قبل قفل الاتصال حتى الطابعة تخلّص آخر حزمة.
    await Future<void>.delayed(bleSettleDelay);
    return null;
  }

  Future<String?> _writeOnce(List<int> bytes) async {
    try {
      final ok = await _channel.invokeMethod<bool>(
        'write',
        <String, Object>{'bytes': Uint8List.fromList(bytes)},
      );
      return (ok ?? false) ? null : 'BLUETOOTH_FAILED';
    } on MissingPluginException {
      return 'BLUETOOTH_UNSUPPORTED';
    } on PlatformException catch (error) {
      return _codeOf(error);
    } catch (_) {
      return 'BLUETOOTH_FAILED';
    }
  }

  /// أكبر حجم حزمة تقبله طابعة BLE الحالية حسب الـ MTU (آيفون فقط).
  Future<int?> _iosMaxWriteLength() async {
    try {
      return await _channel.invokeMethod<int>('maxWriteLength');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> disconnect() async {
    try {
      await _channel.invokeMethod<bool>('disconnect');
    } catch (_) {
      // تجاهل: الاتصال ممكن يكون مقفول أصلاً.
    }
  }

  static String _codeOf(PlatformException error) {
    final message = error.message;
    if (message != null && message.isNotEmpty) return message;
    if (error.code.isNotEmpty) return error.code;
    return 'BLUETOOTH_FAILED';
  }
}
