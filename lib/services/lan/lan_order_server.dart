import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../data/repositories/order_repository.dart';
import '../../data/repositories/product_repository.dart';
import '../../data/repositories/restaurant_table_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../models/models.dart';
import 'lan_menu_html.dart';
import 'lan_portal_html.dart';
import '../../l10n/ui_strings.dart';

/// سيرفر HTTP محلي خفيف (dart:io) لطلبات الزبائن عبر QR على نفس الواي فاي.
/// يعمل بدون إنترنت تماماً ومقيد بالشبكة المحلية.
class LanOrderServer {
  LanOrderServer({
    required this.productRepository,
    required this.tableRepository,
    required this.orderRepository,
    required this.settingsRepository,
  });

  final ProductRepository productRepository;
  final RestaurantTableRepository tableRepository;
  final OrderRepository orderRepository;
  final SettingsRepository settingsRepository;

  HttpServer? _server;
  String? _ip;
  int _port = 8080;
  String _token = '';
  bool _requireToken = true;
  bool _captivePortal = false;

  bool get isRunning => _server != null;
  String? get ip => _ip;
  int get port => _port;
  String get token => _token;
  bool get requireToken => _requireToken;
  bool get captivePortal => _captivePortal;

  /// عنوان المنيو الكامل (مع رقم الطاولة إن وجد).
  String? menuUrl({int? tableId}) {
    if (!isRunning || _ip == null) return null;
    final query = <String>[];
    if (tableId != null) query.add('t=$tableId');
    if (_requireToken && _token.isNotEmpty) query.add('k=$_token');
    final qs = query.isEmpty ? '' : '?${query.join('&')}';
    return 'http://$_ip:$_port/menu$qs';
  }

  /// عنوان صفحة البوابة (Captive Portal) التي تفتح المنيو تلقائياً.
  String? portalUrl() {
    if (!isRunning || _ip == null) return null;
    return 'http://$_ip:$_port/portal';
  }

  Future<bool> start({
    required int port,
    required bool requireToken,
    bool captivePortal = false,
  }) async {
    await stop();
    final safePort = port <= 0 || port > 65535 ? 8080 : port;
    final detected = await detectLanIp();
    try {
      final server = await HttpServer.bind(InternetAddress.anyIPv4, safePort, shared: false);
      _server = server;
      _port = safePort;
      _ip = detected ?? '127.0.0.1';
      _requireToken = requireToken;
      _captivePortal = captivePortal;
      _token = _generateToken();
      server.listen(
        (HttpRequest request) {
          _handle(request);
        },
        onError: (Object error, StackTrace stack) {},
        cancelOnError: false,
      );
      return true;
    } catch (_) {
      _server = null;
      return false;
    }
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    if (server != null) {
      try {
        await server.close(force: true);
      } catch (_) {}
    }
  }

  static Future<String?> detectLanIp() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      String? fallback;
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (addr.isLoopback) continue;
          fallback ??= addr.address;
          if (addr.address.startsWith('192.168.') ||
              addr.address.startsWith('10.') ||
              addr.address.startsWith('172.')) {
            return addr.address;
          }
        }
      }
      return fallback;
    } catch (_) {
      return null;
    }
  }

  static String _generateToken() {
    final random = Random.secure();
    final bytes = List<int>.generate(12, (_) => random.nextInt(256));
    final buffer = StringBuffer();
    for (final b in bytes) {
      buffer.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  bool _authorized(HttpRequest request) {
    if (!_requireToken) return true;
    return request.uri.queryParameters['k'] == _token;
  }

  /// رابط المنيو مع رمز الجلسة إن كان مطلوباً (للتحويل من البوابة).
  String _menuLocation(HttpRequest request) {
    final query = Map<String, String>.from(request.uri.queryParameters);
    if (_requireToken && _token.isNotEmpty) {
      query['k'] = _token;
    }
    final qs = query.isEmpty ? '' : '?${Uri(queryParameters: query).query}';
    return '/menu$qs';
  }

  String _portalLocation(HttpRequest request) {
    final t = request.uri.queryParameters['t'];
    final qs = (t == null || t.isEmpty) ? '' : '?t=${Uri.encodeQueryComponent(t)}';
    return '/portal$qs';
  }

  Future<void> _servePortal(HttpRequest request) async {
    final html = buildPortalHtml(
      storeName: await _storeName(),
      menuUrl: _menuLocation(request),
    );
    request.response.statusCode = 200;
    request.response.headers.contentType = ContentType('text', 'html', charset: 'utf-8');
    request.response.headers.set('Cache-Control', 'no-store');
    request.response.write(html);
    await request.response.close();
  }

  Future<void> _handle(HttpRequest request) async {
    try {
      final path = request.uri.path;
      final normalizedPath = path.isEmpty ? '/' : path;
      if (normalizedPath == '/portal') {
        if (!_captivePortal) {
          await _writeJson(request, 404, <String, dynamic>{'error': 'NOT_FOUND'});
          return;
        }
        await _servePortal(request);
        return;
      }
      if (isCaptivePortalProbePath(normalizedPath)) {
        if (_captivePortal) {
          await _redirect(request, _portalLocation(request));
        } else {
          await _writeJson(request, 404, <String, dynamic>{'error': 'NOT_FOUND'});
        }
        return;
      }
      if (normalizedPath == '/') {
        if (_captivePortal) {
          await _redirect(request, _portalLocation(request));
        } else {
          await _redirect(request, _menuLocation(request));
        }
        return;
      }
      if (!_authorized(request)) {
        await _writeJson(request, 403, <String, dynamic>{'error': 'FORBIDDEN'});
        return;
      }
      if (path == '/menu') {
        await _serveMenu(request);
        return;
      }
      if (path == '/api/menu' && request.method == 'GET') {
        await _serveMenuJson(request);
        return;
      }
      if (path.startsWith('/images/') && request.method == 'GET') {
        await _serveImage(request, path.substring('/images/'.length));
        return;
      }
      if (path == '/api/orders' && request.method == 'POST') {
        await _createOrder(request);
        return;
      }
      if (path.startsWith('/api/orders/') && request.method == 'GET') {
        final rawId = path.substring('/api/orders/'.length);
        final id = int.tryParse(rawId);
        if (id == null) {
          await _writeJson(request, 404, <String, dynamic>{'error': 'NOT_FOUND'});
          return;
        }
        final order = await orderRepository.getOrder(id);
        if (order == null) {
          await _writeJson(request, 404, <String, dynamic>{'error': 'NOT_FOUND'});
          return;
        }
        await _writeJson(request, 200, <String, dynamic>{
          'id': order.id,
          'invoiceNumber': order.invoiceNumber,
          'status': order.orderStatus,
          'total': order.totalAmount,
          'orderType': order.orderType,
          'createdAt': order.saleDate.toIso8601String(),
        });
        return;
      }
      await _writeJson(request, 404, <String, dynamic>{'error': 'NOT_FOUND'});
    } catch (_) {
      try {
        await _writeJson(request, 500, <String, dynamic>{'error': 'SERVER_ERROR'});
      } catch (_) {}
    }
  }

  Future<String> _storeName() async {
    return settingsRepository.getString('app_name', fallback: tr('menu_default'));
  }

  RestaurantTable? _tableById(List<RestaurantTable> tables, int? id) {
    if (id == null) return null;
    for (final table in tables) {
      if (table.id == id) return table;
    }
    return null;
  }

  Future<void> _serveMenu(HttpRequest request) async {
    final tableId = int.tryParse(request.uri.queryParameters['t'] ?? '');
    final tables = await tableRepository.list();
    final table = _tableById(tables, tableId);
    final html = buildMenuHtml(
      storeName: await _storeName(),
      token: _requireToken ? _token : '',
      tableId: tableId,
      tableName: table?.displayName,
    );
    request.response.statusCode = 200;
    request.response.headers.contentType = ContentType('text', 'html', charset: 'utf-8');
    request.response.headers.set('Cache-Control', 'no-store');
    request.response.write(html);
    await request.response.close();
  }

  Future<void> _serveMenuJson(HttpRequest request) async {
    final products = await productRepository.list();
    final tableId = int.tryParse(request.uri.queryParameters['t'] ?? '');
    final tables = await tableRepository.list();
    final table = _tableById(tables, tableId);
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final product in products) {
      if (product.id == null) continue;
      final category = (product.category ?? '').trim().isEmpty ? tr('lan_cat_general') : product.category!.trim();
      final image = await _menuImageUrl(product.imageUrl);
      grouped.putIfAbsent(category, () => <Map<String, dynamic>>[]).add(<String, dynamic>{
        'id': product.id,
        'name': product.name,
        'price': product.sellPrice,
        'unit': product.unit,
        'description': product.description ?? '',
        'image': image,
      });
    }
    final categoryNames = grouped.keys.toList()..sort();
    await _writeJson(request, 200, <String, dynamic>{
      'storeName': await _storeName(),
      'tableId': tableId,
      'tableName': table?.displayName,
      'categories': <Map<String, dynamic>>[
        for (final name in categoryNames)
          <String, dynamic>{'name': name, 'items': grouped[name]},
      ],
    });
  }

  /// رابط صورة المنتج في منيو HTML: data URI أو رابط خارجي كما هو، أو صورة
  /// محلية محفوظة في مجلد التطبيق تُقدَّم عبر هذا السيرفر المحلي.
  Future<String> _menuImageUrl(String? raw) async {
    final value = (raw ?? '').trim();
    if (value.isEmpty) return '';
    if (value.startsWith('data:image') || value.startsWith('http://') || value.startsWith('https://')) {
      return value;
    }
    try {
      final dir = await getApplicationDocumentsDirectory();
      final imagesDir = p.normalize(p.join(dir.path, 'product_images'));
      final normalized = p.normalize(value);
      if (!p.isWithin(imagesDir, normalized)) return '';
      final file = File(normalized);
      if (!await file.exists()) return '';
      final name = p.basename(normalized);
      final suffix = _requireToken && _token.isNotEmpty ? '?k=$_token' : '';
      return '/images/${Uri.encodeComponent(name)}$suffix';
    } catch (_) {
      return '';
    }
  }

  Future<void> _serveImage(HttpRequest request, String encodedName) async {
    String name;
    try {
      name = Uri.decodeComponent(encodedName);
    } catch (_) {
      name = '';
    }
    if (name.isEmpty || name.contains('/') || name.contains('\\') || name.contains('..')) {
      await _writeJson(request, 404, <String, dynamic>{'error': 'NOT_FOUND'});
      return;
    }
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File(p.join(dir.path, 'product_images', name));
      if (!await file.exists()) {
        await _writeJson(request, 404, <String, dynamic>{'error': 'NOT_FOUND'});
        return;
      }
      final bytes = await file.readAsBytes();
      final lower = name.toLowerCase();
      final mime = lower.endsWith('.png')
          ? 'image/png'
          : lower.endsWith('.webp')
              ? 'image/webp'
              : lower.endsWith('.gif')
                  ? 'image/gif'
                  : 'image/jpeg';
      request.response.statusCode = 200;
      request.response.headers.contentType = ContentType.parse(mime);
      request.response.headers.set('Cache-Control', 'public, max-age=86400');
      request.response.add(bytes);
      await request.response.close();
    } catch (_) {
      await _writeJson(request, 500, <String, dynamic>{'error': 'SERVER_ERROR'});
    }
  }

  Future<void> _createOrder(HttpRequest request) async {
    final body = await utf8.decoder.bind(request).join();
    dynamic decoded;
    try {
      decoded = jsonDecode(body);
    } catch (_) {
      await _writeJson(request, 400, <String, dynamic>{'error': 'INVALID_JSON'});
      return;
    }
    if (decoded is! Map) {
      await _writeJson(request, 400, <String, dynamic>{'error': 'INVALID_BODY'});
      return;
    }
    final data = Map<String, dynamic>.from(decoded);
    final tableId = data['tableId'] is num ? (data['tableId'] as num).toInt() : int.tryParse('${data['tableId'] ?? ''}');
    final rawOrderType = (data['orderType'] ?? data['order_type'] ?? '').toString().trim().toLowerCase();
    final orderType = <String>{'dine_in', 'takeaway', 'delivery'}.contains(rawOrderType)
        ? rawOrderType
        : 'dine_in';
    final rawItems = data['items'];
    if (rawItems is! List || rawItems.isEmpty) {
      await _writeJson(request, 400, <String, dynamic>{'error': 'ORDER_EMPTY'});
      return;
    }
    final inputs = <OrderItemInput>[];
    for (final raw in rawItems) {
      if (raw is! Map) continue;
      final productId = raw['productId'] is num
          ? (raw['productId'] as num).toInt()
          : int.tryParse('${raw['productId'] ?? ''}');
      final qtyRaw = raw['quantity'];
      final qty = qtyRaw is num ? qtyRaw.toDouble() : double.tryParse('${qtyRaw ?? ''}') ?? 0;
      if (productId != null && qty > 0) {
        inputs.add(OrderItemInput(productId: productId, quantity: qty));
      }
    }
    if (inputs.isEmpty) {
      await _writeJson(request, 400, <String, dynamic>{'error': 'ORDER_EMPTY'});
      return;
    }
    final tables = await tableRepository.list();
    final table = _tableById(tables, tableId);
    final effectiveTableId = orderType == 'dine_in' ? (table?.id ?? tableId) : null;
    try {
      final order = await orderRepository.createCustomerOrder(
        tableId: effectiveTableId,
        branchId: table?.branchId,
        customerName: data['customerName']?.toString(),
        notes: data['notes']?.toString(),
        items: inputs,
        orderType: orderType,
      );
      await _writeJson(request, 201, <String, dynamic>{
        'id': order.id,
        'invoiceNumber': order.invoiceNumber,
        'status': order.orderStatus,
        'total': order.totalAmount,
        'orderType': order.orderType,
        'createdAt': order.saleDate.toIso8601String(),
      });
    } catch (error) {
      await _writeJson(request, 400, <String, dynamic>{'error': '$error'});
    }
  }

  Future<void> _redirect(HttpRequest request, String location) async {
    request.response.statusCode = 302;
    request.response.headers.set(HttpHeaders.locationHeader, location);
    await request.response.close();
  }

  Future<void> _writeJson(HttpRequest request, int status, Map<String, dynamic> body) async {
    request.response.statusCode = status;
    request.response.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
    request.response.headers.set('Cache-Control', 'no-store');
    request.response.write(jsonEncode(body));
    await request.response.close();
  }
}
