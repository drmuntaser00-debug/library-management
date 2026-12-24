import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../models/models.dart';

/// شاشة زبون على الكاشير: يفتح المتصفح على عنوان الجهاز ويشاهد
/// أصناف الفاتورة الحالية والإجمالي لحظياً (عبر الشبكة المحلية).
class CustomerDisplayServer {
  CustomerDisplayServer._();

  static final CustomerDisplayServer instance = CustomerDisplayServer._();

  static const int defaultPort = 8091;

  HttpServer? _server;
  int _port = defaultPort;
  String? _ip;
  Map<String, dynamic> _payload = <String, dynamic>{
    'invoice': '',
    'status': 'idle',
    'items': <Map<String, dynamic>>[],
    'subtotal': 0,
    'discount': 0,
    'tax': 0,
    'total': 0,
    'paid': 0,
    'storeName': '',
  };

  bool get isRunning => _server != null;
  String? get ip => _ip;
  int get port => _port;

  String? get url => isRunning && _ip != null ? 'http://$_ip:$_port/' : null;

  Future<bool> start({required String storeName, int port = defaultPort}) async {
    await stop();
    _payload['storeName'] = storeName;
    _ip = await _detectIp();
    try {
      final server = await HttpServer.bind(InternetAddress.anyIPv4, port, shared: false);
      _server = server;
      _port = port;
      server.listen(
        _handle,
        onError: (Object _) {},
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

  static Future<String?> _detectIp() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (addr.address.startsWith('192.168.') ||
              addr.address.startsWith('10.') ||
              addr.address.startsWith('172.')) {
            return addr.address;
          }
        }
      }
    } catch (_) {}
    return null;
  }

  /// ينشر فاتورة جارية على شاشة الزبون.
  void publishCart({
    required List<SaleItem> items,
    required double subtotal,
    required double discount,
    required double tax,
    required double total,
    String invoice = '',
    double paid = 0,
  }) {
    _payload = <String, dynamic>{
      'invoice': invoice,
      'status': 'cart',
      'items': <Map<String, dynamic>>[
        for (final item in items)
          <String, dynamic>{
            'name': item.productName,
            'qty': item.quantity,
            'price': item.unitPrice,
            'total': item.total,
          },
      ],
      'subtotal': subtotal,
      'discount': discount,
      'tax': tax,
      'total': total,
      'paid': paid,
      'storeName': _payload['storeName'] ?? '',
    };
  }

  /// ينشر فاتورة مكتملة (شاشة شكر وإجمالي).
  void publishSale(Sale sale, List<SaleItem> items) {
    _payload = <String, dynamic>{
      'invoice': sale.invoiceNumber,
      'status': 'paid',
      'items': <Map<String, dynamic>>[
        for (final item in items)
          <String, dynamic>{
            'name': item.productName,
            'qty': item.quantity,
            'price': item.unitPrice,
            'total': item.total,
          },
      ],
      'subtotal': sale.subtotal,
      'discount': sale.discount,
      'tax': sale.taxAmount,
      'total': sale.totalAmount,
      'paid': sale.paidAmount,
      'storeName': _payload['storeName'] ?? '',
    };
  }

  void clear() {
    _payload = <String, dynamic>{
      'invoice': '',
      'status': 'idle',
      'items': <Map<String, dynamic>>[],
      'subtotal': 0,
      'discount': 0,
      'tax': 0,
      'total': 0,
      'paid': 0,
      'storeName': _payload['storeName'] ?? '',
    };
  }

  Future<void> _handle(HttpRequest request) async {
    try {
      final path = request.uri.path;
      if (path.startsWith('/api/state')) {
        request.response.statusCode = 200;
        request.response.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
        request.response.headers.set('Cache-Control', 'no-store');
        request.response.write(jsonEncode(_payload));
        await request.response.close();
        return;
      }
      request.response.statusCode = 200;
      request.response.headers.contentType = ContentType('text', 'html', charset: 'utf-8');
      request.response.headers.set('Cache-Control', 'no-store');
      request.response.write(_htmlPage());
      await request.response.close();
    } catch (_) {
      try {
        await request.response.close();
      } catch (_) {}
    }
  }

  String _htmlPage() => '''<!DOCTYPE html>
<html lang="ar" dir="rtl"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>شاشة الزبون</title>
<style>
body{font-family:system-ui,-apple-system,'Segoe UI',sans-serif;background:#0f172a;color:#e2e8f0;margin:0;padding:24px}
h1{font-size:22px;margin:0 0 16px}
.items{min-height:40vh}
.row{display:flex;justify-content:space-between;padding:8px 0;border-bottom:1px solid #1e293b;font-size:20px}
.totals{margin-top:16px;font-size:22px}
.total{font-size:34px;font-weight:800;color:#4ade80}
.muted{color:#94a3b8}
</style></head><body>
<h1 id="store">-</h1>
<div id="status" class="muted"></div>
<div class="items" id="items"></div>
<div class="totals">
<div class="row"><span>المجموع</span><span id="subtotal">0</span></div>
<div class="row"><span>الخصم</span><span id="discount">0</span></div>
<div class="row"><span>الضريبة</span><span id="tax">0</span></div>
<div class="row"><span>الإجمالي</span><span class="total" id="total">0</span></div>
</div>
<script>
const money = v => (Number(v||0)).toFixed(2);
async function tick(){
 try{
  const r = await fetch('/api/state?t=' + Date.now());
  const d = await r.json();
  document.getElementById('store').textContent = d.storeName || '';
  document.getElementById('status').textContent = d.status === 'paid' ? ('تم الدفع - ' + (d.invoice||'')) : 'الفاتورة الجارية';
  const box = document.getElementById('items');
  box.innerHTML = (d.items||[]).map(i => '<div class="row"><span>'+i.name+' × '+i.qty+'</span><span>'+money(i.total)+'</span></div>').join('');
  document.getElementById('subtotal').textContent = money(d.subtotal);
  document.getElementById('discount').textContent = money(d.discount);
  document.getElementById('tax').textContent = money(d.tax);
  document.getElementById('total').textContent = money(d.total);
 }catch(e){}
}
tick(); setInterval(tick, 2000);
</script></body></html>''';
}
