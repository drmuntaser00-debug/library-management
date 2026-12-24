import 'dart:convert';

import '../../models/models.dart';
import 'integration_hooks.dart';

/// منصات التوصيل (خطافات لمرحلة الإنترنت):
/// استقبال طلب خارجي وتحويله لطلب داخلي، وإرسال تغيير الحالة للمنصة.
enum DeliveryPlatform { talabat, elmenus, otlob, ownApp }

const Map<DeliveryPlatform, String> deliveryPlatformKeys = <DeliveryPlatform, String>{
  DeliveryPlatform.talabat: 'talabat',
  DeliveryPlatform.elmenus: 'elmenus',
  DeliveryPlatform.otlob: 'otlob',
  DeliveryPlatform.ownApp: 'own_app',
};

const Map<DeliveryPlatform, String> deliveryPlaceholderAr = <DeliveryPlatform, String>{
  DeliveryPlatform.talabat: 'طلبات: يُستقبل الطلب ويُحوّل لطلب فرع عند تفعيل الربط بالحساب التجاري.',
  DeliveryPlatform.elmenus: 'إلمينس: نفس الفكرة — الطلب الخارجي يظهر في «طلبات واردة».',
  DeliveryPlatform.otlob: 'أوتلوب: خطاف استقبال جاهز للتفعيل.',
  DeliveryPlatform.ownApp: 'تطبيقك الخاص: يستخدم نفس REST contract الموجود في README.',
};

/// معرّف منتج منصة التوصيل إلى رقم المنتج الداخلي.
class DeliveryItemMapping {
  const DeliveryItemMapping({required this.platformItemId, required this.productId});

  final String platformItemId;
  final int productId;
}

/// طلب خارجي كما يصل (بند + كمية + ملاحظات).
class ExternalOrderLine {
  const ExternalOrderLine({
    required this.platformItemId,
    required this.quantity,
    this.name = '',
    this.notes,
  });

  final String platformItemId;
  final double quantity;
  final String name;
  final String? notes;
}

class ExternalOrder {
  const ExternalOrder({
    required this.platform,
    required this.reference,
    required this.customerName,
    required this.customerPhone,
    required this.lines,
  });

  final DeliveryPlatform platform;
  final String reference;
  final String customerName;
  final String customerPhone;
  final List<ExternalOrderLine> lines;

  /// يحوّل الطلب الخارجي إلى بنود داخلية عبر خريطة المنتجات.
  List<({int productId, double quantity, String name})> resolve(
    List<DeliveryItemMapping> mappings,
  ) {
    final byId = <String, int>{
      for (final mapping in mappings) mapping.platformItemId: mapping.productId,
    };
    final resolved = <({int productId, double quantity, String name})>[];
    for (final line in lines) {
      final productId = byId[line.platformItemId];
      if (productId == null || line.quantity <= 0) continue;
      resolved.add((productId: productId, quantity: line.quantity, name: line.name));
    }
    return resolved;
  }
}

/// حمولة تغيير حالة الطلب إلى المنصة (لا تُرسل بدون إنترنت/حساب).
String? buildDeliveryStatusPayload({
  required IntegrationFlags flags,
  required DeliveryPlatform platform,
  required String reference,
  required String status,
}) {
  final enabledKey = integrationSettingKeys[integrationChannelKeys[IntegrationChannel.whatsapp]];
  if (enabledKey == null) return null;
  final allowed = platform == DeliveryPlatform.ownApp ? true : flags.whatsapp;
  if (!allowed) return null;
  return jsonEncode(<String, dynamic>{
    'platform': deliveryPlatformKeys[platform],
    'reference': reference,
    'status': status,
    'updatedAt': DateTime.now().toIso8601String(),
  });
}

/// اسم العميل كما يظهر في شاشة الطلبات الواردة.
String externalOrderLabel(ExternalOrder order) =>
    '${order.customerName} • ${deliveryPlatformKeys[order.platform]} • ${order.reference}';

/// ملخص مالي سريع لطلب خارجي داخل التطبيق.
String externalOrderSummary(Sale sale) => '${sale.invoiceNumber} • ${sale.totalAmount.toStringAsFixed(2)}';
