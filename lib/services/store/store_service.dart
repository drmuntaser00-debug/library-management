import 'dart:convert';

import 'package:appwrite/appwrite.dart';

import '../../data/repositories/product_repository.dart';
import '../../data/repositories/sales_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../models/sale.dart';

/// رد دالة المتجر.
class StoreApiResult {
  const StoreApiResult(this.status, this.body);
  final int status;
  final Map<String, dynamic> body;

  bool get ok => status >= 200 && status < 300 && body['error'] == null;
  String get error => '${body['error'] ?? 'SERVER_ERROR'}';
}

/// خطأ من المتجر الأونلاين، [code] من رد الدالة أو NETWORK أو NO_ACCOUNT.
class StoreException implements Exception {
  const StoreException(this.code);
  final String code;
  @override
  String toString() => 'StoreException($code)';
}

abstract class StoreApi {
  Future<StoreApiResult> call(String action, Map<String, Object?> body);
}

/// يكلم دالة storefront على Appwrite بجلسة صاحب المحل.
class AppwriteStoreApi implements StoreApi {
  AppwriteStoreApi(Client client) : _functions = Functions(client);
  final Functions _functions;

  @override
  Future<StoreApiResult> call(String action, Map<String, Object?> body) async {
    try {
      final execution = await _functions.createExecution(
        functionId: 'storefront',
        body: jsonEncode(<String, Object?>{...body, 'action': action}),
        xasync: false,
      );
      var parsed = <String, dynamic>{};
      try {
        final decoded = jsonDecode(execution.responseBody);
        if (decoded is Map<String, dynamic>) parsed = decoded;
      } catch (_) {}
      return StoreApiResult(execution.responseStatusCode, parsed);
    } on AppwriteException catch (_) {
      throw const StoreException('NETWORK');
    }
  }
}

/// إعدادات المتجر المحفوظة على الجهاز.
class StoreProfile {
  const StoreProfile({
    this.slug = '',
    this.name = '',
    this.phone = '',
    this.currency = '',
    this.enabled = true,
    this.publishedAt,
  });

  final String slug;
  final String name;
  final String phone;
  final String currency;
  final bool enabled;
  final DateTime? publishedAt;

  bool get isPublished => publishedAt != null && slug.isNotEmpty;

  StoreProfile copyWith({String? slug, String? name, String? phone, String? currency, bool? enabled, DateTime? publishedAt}) =>
      StoreProfile(
        slug: slug ?? this.slug,
        name: name ?? this.name,
        phone: phone ?? this.phone,
        currency: currency ?? this.currency,
        enabled: enabled ?? this.enabled,
        publishedAt: publishedAt ?? this.publishedAt,
      );
}

class OnlineOrderLine {
  const OnlineOrderLine({required this.key, required this.name, required this.qty, required this.price});
  final String key;
  final String name;
  final double qty;
  final double price;
  double get total => qty * price;
}

class OnlineOrder {
  const OnlineOrder({
    required this.id,
    required this.orderNo,
    required this.customer,
    required this.phone,
    required this.address,
    required this.note,
    required this.lines,
    required this.total,
    required this.status,
    required this.invoice,
    required this.createdAt,
  });

  final String id;
  final String orderNo;
  final String customer;
  final String phone;
  final String address;
  final String note;
  final List<OnlineOrderLine> lines;
  final double total;
  final String status;
  final String invoice;
  final DateTime createdAt;

  bool get isOpen => status == 'new' || status == 'accepted';

  factory OnlineOrder.fromJson(Map<String, dynamic> j) => OnlineOrder(
        id: '${j['id'] ?? ''}',
        orderNo: '${j['orderNo'] ?? ''}',
        customer: '${j['customer'] ?? ''}',
        phone: '${j['phone'] ?? ''}',
        address: '${j['address'] ?? ''}',
        note: '${j['note'] ?? ''}',
        lines: <OnlineOrderLine>[
          for (final l in (j['items'] as List? ?? const <Object?>[]))
            if (l is Map)
              OnlineOrderLine(
                key: '${l['key'] ?? ''}',
                name: '${l['name'] ?? ''}',
                qty: ((l['qty'] as num?) ?? 0).toDouble(),
                price: ((l['price'] as num?) ?? 0).toDouble(),
              ),
        ],
        total: ((j['total'] as num?) ?? 0).toDouble(),
        status: '${j['status'] ?? 'new'}',
        invoice: '${j['invoice'] ?? ''}',
        createdAt: DateTime.tryParse('${j['createdAt'] ?? ''}')?.toLocal() ?? DateTime.now(),
      );
}

/// المتجر الأونلاين: نشر الأصناف، استلام الطلبات، والتسليم بفاتورة محلية.
class StoreService {
  StoreService({
    required StoreApi api,
    required this.shop,
    required SettingsRepository settings,
    required ProductRepository products,
    required SalesRepository sales,
  })  : _api = api,
        _settings = settings,
        _products = products,
        _sales = sales;

  final StoreApi _api;
  final String shop;
  final SettingsRepository _settings;
  final ProductRepository _products;
  final SalesRepository _sales;

  static const String _kSlug = 'store_slug';
  static const String _kName = 'store_name';
  static const String _kPhone = 'store_phone';
  static const String _kCurrency = 'store_currency';
  static const String _kEnabled = 'store_enabled';
  static const String _kPublished = 'store_published_at';

  /// مفتاح إعداد زيارات صفحة المتجر في شهر (لمؤشر نسبة التحويل).
  static String viewsKey(DateTime month) =>
      'store_views_${month.year}-${month.month.toString().padLeft(2, '0')}';

  static final RegExp slugPattern = RegExp(r'^[a-z0-9](?:[a-z0-9-]{1,38}[a-z0-9])$');

  Future<StoreProfile> loadProfile() async => StoreProfile(
        slug: await _settings.getString(_kSlug),
        name: await _settings.getString(_kName),
        phone: await _settings.getString(_kPhone),
        currency: await _settings.getString(_kCurrency),
        enabled: (await _settings.getString(_kEnabled, fallback: 'true')) != 'false',
        publishedAt: DateTime.tryParse(await _settings.getString(_kPublished)),
      );

  Future<StoreApiResult> _call(String action, Map<String, Object?> body) async {
    final result = await _api.call(action, <String, Object?>{...body, 'shop': shop});
    if (!result.ok) throw StoreException(result.error);
    return result;
  }

  /// ينشر المتجر: الأصناف اللي المحل اختار يعرضها (الأدوية مخفية لحد ما
  /// المحل يختار، ودواء الروشتة ما بيتنشرش أبدًا)، بالكمية المتاحة.
  Future<int> publish(StoreProfile profile, {int? branchId}) async {
    final slug = profile.slug.trim().toLowerCase();
    if (!slugPattern.hasMatch(slug) || slug.contains('--')) throw const StoreException('BAD_SLUG');
    if (profile.name.trim().isEmpty) throw const StoreException('NAME_REQUIRED');
    final items = await _products.list(branchId: branchId);
    final payload = <Map<String, Object?>>[
      for (final p in items)
        if (p.id != null && p.publishOnline)
          <String, Object?>{
            'key': '${p.id}',
            'name': p.name,
            'price': p.sellPrice,
            'category': p.category ?? '',
            'qty': p.isService ? null : (p.stock < 0 ? 0 : p.stock.floor()),
            'unit': p.unit,
            'image': p.imageUrl ?? '',
          },
    ];
    final result = await _call('publish', <String, Object?>{
      'profile': <String, Object?>{
        'slug': slug,
        'name': profile.name.trim(),
        'phone': profile.phone.trim(),
        'currency': profile.currency.trim(),
        'enabled': profile.enabled,
      },
      'products': payload,
    });
    await _settings.setValues(<String, String>{
      _kSlug: slug,
      _kName: profile.name.trim(),
      _kPhone: profile.phone.trim(),
      _kCurrency: profile.currency.trim(),
      _kEnabled: '${profile.enabled}',
      _kPublished: DateTime.now().toIso8601String(),
    });
    return ((result.body['products'] as num?) ?? payload.length).toInt();
  }

  Future<List<OnlineOrder>> orders({String? status}) async {
    final result = await _call('orders', <String, Object?>{if (status != null) 'status': status});
    return <OnlineOrder>[
      for (final o in (result.body['orders'] as List? ?? const <Object?>[]))
        if (o is Map<String, dynamic>) OnlineOrder.fromJson(o),
    ];
  }

  Future<void> accept(OnlineOrder order) => _call('set_status', <String, Object?>{'id': order.id, 'status': 'accepted'});

  Future<void> reject(OnlineOrder order) => _call('set_status', <String, Object?>{'id': order.id, 'status': 'rejected'});

  /// التسليم: فاتورة محلية بالأصناف (تخصم من المخزون) وتحصيل نقدي، ثم قفل الطلب أونلاين.
  Future<Sale> deliver(OnlineOrder order, {String paymentMethod = 'cash', int? branchId}) async {
    final drafts = <SaleItemDraft>[];
    for (final line in order.lines) {
      final id = int.tryParse(line.key);
      final product = id == null ? null : await _products.getById(id);
      if (product != null && !product.isService) {
        drafts.add(SaleItemDraft(productId: id!, productName: line.name, quantity: line.qty, unitPrice: line.price));
      } else {
        drafts.add(SaleItemDraft.service(productName: line.name, quantity: line.qty, unitPrice: line.price));
      }
    }
    final sale = await _sales.createSale(
      customerName: order.customer,
      items: drafts,
      paymentMethod: paymentMethod,
      paidAmount: order.total,
      branchId: branchId,
      orderType: 'online',
      notes: '${order.orderNo} · ${order.phone}',
      idempotencyKey: 'online-${order.id}',
    );
    if (order.status == 'new') await accept(order);
    await _call('set_status', <String, Object?>{'id': order.id, 'status': 'delivered', 'invoice': sale.invoiceNumber});
    return sale;
  }

  /// زيارات صفحة المتجر في الشهر، وبتتحفظ على الجهاز لمؤشرات الأداء.
  Future<int> refreshViews(DateTime month) async {
    final from = DateTime(month.year, month.month, 1);
    final to = DateTime(month.year, month.month + 1, 1);
    String day(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final result = await _call('stats', <String, Object?>{'from': day(from), 'to': day(to)});
    var views = 0;
    for (final d in (result.body['days'] as List? ?? const <Object?>[])) {
      if (d is Map) views += ((d['views'] as num?) ?? 0).toInt();
    }
    await _settings.setValue(viewsKey(month), '$views');
    return views;
  }
}
