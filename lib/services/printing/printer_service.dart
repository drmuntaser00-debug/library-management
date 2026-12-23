import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:printing/printing.dart';

import '../../data/repositories/settings_repository.dart';
import '../export/pdf_receipt.dart';
import 'bluetooth_printer.dart';
import 'escpos_builder.dart';
import 'receipt_layout.dart';

/// نوع اتصال الطابعة الحرارية.
enum PrinterTransport { network, bluetooth, system }

/// إعدادات الطابعة الحرارية.
class PrinterConfig {
  const PrinterConfig({
    required this.enabled,
    required this.transport,
    required this.host,
    required this.port,
    required this.paperWidthMm,
    this.bluetoothAddress = '',
    this.bluetoothName = '',
  });

  final bool enabled;
  final PrinterTransport transport;
  final String host;
  final int port;
  final int paperWidthMm;
  final String bluetoothAddress;
  final String bluetoothName;

  bool get isConfigured {
    if (!enabled) return false;
    switch (transport) {
      case PrinterTransport.network:
        return host.trim().isNotEmpty;
      case PrinterTransport.bluetooth:
        return bluetoothAddress.trim().isNotEmpty;
      case PrinterTransport.system:
        return true;
    }
  }
}

/// خدمة الطباعة: تبني أوامر ESC/POS وترسلها للطابعة:
/// - عبر الشبكة TCP (منفذ 9100 افتراضياً)
/// - عبر البلوتوث الكلاسيكي SPP (أندرويد عبر القناة الأصلية)
/// - عبر حوار الطباعة الخاص بالنظام (USB/كمبيوتر/طابعة معرّفة في النظام)
/// لا تفشل التطبيق عند عدم وجود طابعة — تعيد null عند النجاح أو كود خطأ مقروء.
class PrinterService {
  PrinterService(this._settingsRepository);

  final SettingsRepository _settingsRepository;

  final BluetoothPrinterConnection bluetooth = BluetoothPrinterConnection();

  static const String kEnabled = 'printer_enabled';
  static const String kTransport = 'printer_transport';
  static const String kHost = 'printer_host';
  static const String kPort = 'printer_port';
  static const String kPaperWidth = 'printer_paper_width';
  static const String kBluetoothAddress = 'printer_bluetooth_address';
  static const String kBluetoothName = 'printer_bluetooth_name';

  Future<PrinterConfig> loadConfig() async {
    final enabled = await _settingsRepository.getBool(kEnabled, fallback: false);
    final transportRaw = await _settingsRepository.getString(kTransport, fallback: 'network');
    final host = await _settingsRepository.getString(kHost, fallback: '');
    final port = await _settingsRepository.getInt(kPort, fallback: 9100);
    final width = await _settingsRepository.getInt(kPaperWidth, fallback: 80);
    final btAddress = await _settingsRepository.getString(kBluetoothAddress, fallback: '');
    final btName = await _settingsRepository.getString(kBluetoothName, fallback: '');
    return PrinterConfig(
      enabled: enabled,
      transport: _transportFromString(transportRaw),
      host: host,
      port: port <= 0 ? 9100 : port,
      paperWidthMm: width == 58 ? 58 : 80,
      bluetoothAddress: btAddress,
      bluetoothName: btName,
    );
  }

  /// حفظ الإعدادات. أي حقل غير مُرسل يُبقي قيمته المحفوظة (توافقاً مع شاشة الإعدادات القديمة).
  Future<void> saveConfig({
    required bool enabled,
    PrinterTransport? transport,
    required String host,
    required int port,
    required int paperWidthMm,
    String? bluetoothAddress,
    String? bluetoothName,
  }) async {
    final existing = await loadConfig();
    final resolvedTransport = transport ?? existing.transport;
    final resolvedBtAddress = bluetoothAddress ?? existing.bluetoothAddress;
    final resolvedBtName = bluetoothName ?? existing.bluetoothName;
    await _settingsRepository.setValues(<String, String>{
      kEnabled: enabled ? '1' : '0',
      kTransport: _transportToString(resolvedTransport),
      kHost: host.trim(),
      kPort: '${port <= 0 ? 9100 : port}',
      kPaperWidth: '${paperWidthMm == 58 ? 58 : 80}',
      kBluetoothAddress: resolvedBtAddress.trim(),
      kBluetoothName: resolvedBtName.trim(),
    });
  }

  static PrinterTransport _transportFromString(String value) {
    switch (value) {
      case 'bluetooth':
        return PrinterTransport.bluetooth;
      case 'system':
        return PrinterTransport.system;
      default:
        return PrinterTransport.network;
    }
  }

  static String _transportToString(PrinterTransport transport) {
    switch (transport) {
      case PrinterTransport.network:
        return 'network';
      case PrinterTransport.bluetooth:
        return 'bluetooth';
      case PrinterTransport.system:
        return 'system';
    }
  }

  /// إرسال سطور إيصال جاهزة للطابعة. يعيد null عند النجاح أو كود خطأ.
  Future<String?> printLines(List<ReceiptLine> lines) async {
    final config = await loadConfig();
    if (!config.isConfigured) return 'NO_PRINTER';
    if (config.transport == PrinterTransport.system) {
      return _layoutPdf(
        () => buildReceiptLinesPdf(lines: lines, paperWidthMm: config.paperWidthMm),
      );
    }
    final builder = EscPosBuilder(paperWidthMm: config.paperWidthMm);
    builder.buildFromLines(lines);
    return sendBytes(builder.bytes, config);
  }

  /// إرسال بيانات خام (مثل ملصق باركود/QR).
  Future<String?> sendBytes(List<int> bytes, PrinterConfig config) async {
    switch (config.transport) {
      case PrinterTransport.network:
        return _sendTcp(bytes, config);
      case PrinterTransport.bluetooth:
        return _sendBluetooth(bytes, config);
      case PrinterTransport.system:
        return 'SYSTEM_TRANSPORT_NEEDS_PDF';
    }
  }

  Future<String?> _sendTcp(List<int> bytes, PrinterConfig config) async {
    Socket? socket;
    try {
      socket = await Socket.connect(
        config.host,
        config.port,
        timeout: const Duration(seconds: 4),
      );
      socket.add(bytes);
      await socket.flush();
      return null;
    } on TimeoutException {
      return 'TIMEOUT';
    } catch (_) {
      return 'CONNECTION_FAILED';
    } finally {
      try {
        await socket?.close();
      } catch (_) {}
    }
  }

  Future<String?> _sendBluetooth(List<int> bytes, PrinterConfig config) async {
    final connectError = await bluetooth.connect(config.bluetoothAddress);
    if (connectError != null) return connectError;
    try {
      return await bluetooth.writeBytes(bytes);
    } finally {
      await bluetooth.disconnect();
    }
  }

  Future<String?> _layoutPdf(Future<Uint8List> Function() builder) async {
    try {
      final bytes = await builder();
      await Printing.layoutPdf(onLayout: (format) async => bytes);
      return null;
    } catch (_) {
      return 'PRINT_FAILED';
    }
  }

  /// طباعة ملصق QR لمنتج أو مشترك.
  Future<String?> printQrLabel({
    required String title,
    required String subtitle,
    required String qrData,
  }) async {
    final config = await loadConfig();
    if (!config.isConfigured) return 'NO_PRINTER';
    if (config.transport == PrinterTransport.system) {
      return _layoutPdf(
        () => buildQrLabelPdf(title: title, subtitle: subtitle, qrData: qrData),
      );
    }
    final width = charsPerLineForPaperWidth(config.paperWidthMm);
    final builder = EscPosBuilder(paperWidthMm: config.paperWidthMm);
    builder.init();
    builder.align(ReceiptAlign.center);
    builder.bold(true);
    for (final line in wrapText(title, width)) {
      builder.text(line);
    }
    builder.bold(false);
    for (final line in wrapText(subtitle, width)) {
      builder.text(line);
    }
    builder.feed(1);
    builder.align(ReceiptAlign.center);
    builder.qrCode(qrData);
    builder.feed(3);
    builder.cut();
    return sendBytes(builder.bytes, config);
  }
}
