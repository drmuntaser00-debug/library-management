import 'dart:async';
import 'dart:convert';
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
  PrinterService(this._settingsRepository, {this.serverPrinter});

  final SettingsRepository _settingsRepository;

  /// لما الجهاز متصل بتطبيق «سيرفر الشبكة»، الإيصالات بتتطبع على طابعة السيرفر.
  /// الطابعة نفسها بتتظبط من تطبيق السيرفر بس.
  final ServerPrinterLink? serverPrinter;

  /// عرض الورق اللي الإيصال يترتب عليه (من طابعة السيرفر لو الجهاز متصل بيه).
  Future<int> paperWidthMm() async {
    final remote = serverPrinter;
    if (remote != null) {
      final width = await remote.paperWidthMm();
      if (width != null) return width;
    }
    return (await loadConfig()).paperWidthMm;
  }

  final BluetoothPrinterConnection bluetooth = BluetoothPrinterConnection();

  static const String kEnabled = 'printer_enabled';
  static const String kTransport = 'printer_transport';
  static const String kHost = 'printer_host';
  static const String kPort = 'printer_port';
  static const String kPaperWidth = 'printer_paper_width';
  static const String kBluetoothAddress = 'printer_bluetooth_address';
  static const String kBluetoothName = 'printer_bluetooth_name';

  /// إعدادات الطابعة الفعلية: لو الجهاز متصل بسيرفر الشبكة، الطابعة هي طابعة السيرفر.
  Future<PrinterConfig> loadConfig() async {
    final remote = serverPrinter;
    if (remote != null && await remote.isConnected()) {
      final width = await remote.paperWidthMm() ?? 80;
      return PrinterConfig(
        enabled: true,
        transport: PrinterTransport.network,
        host: ServerPrinterLink.remoteHost,
        port: 0,
        paperWidthMm: width,
      );
    }
    return loadLocalConfig();
  }

  /// إعدادات الطابعة المحفوظة على الجهاز ده (تطبيق السيرفر بيظبطها).
  Future<PrinterConfig> loadLocalConfig() async {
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
    final existing = await loadLocalConfig();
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
    final remote = serverPrinter;
    if (remote != null && await remote.isConnected()) {
      return remote.printLines(lines);
    }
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

  /// أقسام ليها طابعة خاصة (طابعة شبكة لكل قسم، بتتظبط من تطبيق السيرفر).
  /// القسم اللي ملوش طابعة بيطبع على الطابعة الرئيسية.
  static const List<String> stations = <String>['lab', 'pharmacy', 'reception', 'doctor'];

  static String stationKey(String station, String field) => 'printer_station_${station}_$field';

  static bool isValidStation(String? station) => station != null && stations.contains(station);

  /// طابعة القسم المحفوظة على الجهاز ده (طابعة شبكة TCP)، أو null لو مش متظبطة.
  Future<PrinterConfig?> loadStationConfig(String station) async {
    if (!isValidStation(station)) return null;
    final host = (await _settingsRepository.getString(stationKey(station, 'host'))).trim();
    if (host.isEmpty) return null;
    final port = await _settingsRepository.getInt(stationKey(station, 'port'), fallback: 9100);
    final width = await _settingsRepository.getInt(stationKey(station, 'width'), fallback: 80);
    return PrinterConfig(
      enabled: true,
      transport: PrinterTransport.network,
      host: host,
      port: port <= 0 ? 9100 : port,
      paperWidthMm: width == 58 ? 58 : 80,
    );
  }

  Future<void> saveStationConfig(String station, {required String host, int port = 9100, int paperWidthMm = 80}) async {
    if (!isValidStation(station)) return;
    await _settingsRepository.setValues(<String, String>{
      stationKey(station, 'host'): host.trim(),
      stationKey(station, 'port'): '${port <= 0 ? 9100 : port}',
      stationKey(station, 'width'): '${paperWidthMm == 58 ? 58 : 80}',
    });
  }

  /// طباعة في قسم معيّن (طلب الفحوصات في المعمل مثلاً). الجهاز المتصل بالسيرفر
  /// بيبعتها للسيرفر وهو يطبعها على طابعة القسم، وغيره بيطبع على طابعة القسم
  /// لو متظبطة على الجهاز، وإلا على الطابعة الرئيسية.
  Future<String?> printLinesAt(String station, List<ReceiptLine> lines) async {
    final remote = serverPrinter;
    if (remote != null && await remote.isConnected()) {
      return remote.printLines(lines, station: station);
    }
    final config = await loadStationConfig(station);
    if (config == null) return printLines(lines);
    final builder = EscPosBuilder(paperWidthMm: config.paperWidthMm);
    builder.buildFromLines(lines);
    return _sendTcp(builder.bytes, config);
  }

  /// إرسال بيانات خام (مثل ملصق باركود/QR).
  Future<String?> sendBytes(List<int> bytes, PrinterConfig config) async {
    final remote = serverPrinter;
    if (config.host == ServerPrinterLink.remoteHost && remote != null) {
      return remote.sendRaw(bytes);
    }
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

/// وصلة الطباعة عبر سيرفر الشبكة: الجهاز يبعت سطور الإيصال، والسيرفر يطبعها.
class ServerPrinterLink {
  ServerPrinterLink({required this.connection});

  /// علامة داخلية في PrinterConfig.host معناها «اطبع على طابعة السيرفر».
  static const String remoteHost = '@network-server';

  /// بيرجع عنوان السيرفر والتوكن لو الجهاز متصل، وإلا null.
  final Future<({String hubUrl, String token})?> Function() connection;

  Future<bool> isConnected() async => (await connection()) != null;

  Uri? _uri(String base, String path) {
    final clean = base.trim().replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.tryParse('$clean$path');
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return null;
    return uri;
  }

  Future<int?> paperWidthMm({Duration timeout = const Duration(seconds: 4)}) async {
    final link = await connection();
    if (link == null) return null;
    final uri = _uri(link.hubUrl, '/api/print/info');
    if (uri == null) return null;
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.getUrl(uri).timeout(timeout);
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${link.token}');
      final response = await request.close().timeout(timeout);
      final body = await utf8.decoder.bind(response).join().timeout(timeout);
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(body);
      final width = decoded is Map ? decoded['paperWidthMm'] : null;
      if (width == 58 || width == 80) return width as int;
      return null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<String?> printLines(
    List<ReceiptLine> lines, {
    String? station,
    Duration timeout = const Duration(seconds: 15),
  }) =>
      _post('/api/print/receipt', <String, Object>{
        'lines': lines.map((l) => l.toJson()).toList(),
        if (station != null) 'station': station,
      }, timeout: timeout);

  /// أوامر ESC/POS جاهزة (ملصقات، QR، فتح درج النقود) تتبعت لطابعة السيرفر.
  Future<String?> sendRaw(
    List<int> bytes, {
    Duration timeout = const Duration(seconds: 15),
  }) =>
      _post('/api/print/raw', <String, Object>{'data': base64Encode(bytes)}, timeout: timeout);

  Future<String?> _post(
    String path,
    Map<String, Object> payload, {
    required Duration timeout,
  }) async {
    final link = await connection();
    if (link == null) return 'NO_PRINTER';
    final uri = _uri(link.hubUrl, path);
    if (uri == null) return 'NO_PRINTER';
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.postUrl(uri).timeout(timeout);
      request.headers.contentType = ContentType.json;
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${link.token}');
      request.write(jsonEncode(payload));
      final response = await request.close().timeout(timeout);
      final body = await utf8.decoder.bind(response).join().timeout(timeout);
      if (response.statusCode == 200) return null;
      if (response.statusCode == 503) return 'NO_SERVER_PRINTER';
      try {
        final decoded = jsonDecode(body);
        final code = decoded is Map ? '${decoded['error'] ?? ''}' : '';
        if (code.isNotEmpty) return code;
      } catch (_) {}
      return 'SERVER_PRINT_FAILED';
    } catch (_) {
      return 'SERVER_UNREACHABLE';
    } finally {
      client.close(force: true);
    }
  }
}
