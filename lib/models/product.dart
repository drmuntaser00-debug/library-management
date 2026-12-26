import 'sale.dart';
import '../utils/type_parsers.dart';
import '../l10n/ui_strings.dart';

/// نوع الصنف اللي بيتعمل عند الطلب (وجبة): بيتباع من غير مخزون ويروح المطبخ.
const String kMadeToOrder = 'made_to_order';

class Product {
  const Product({
    this.id,
    required this.name,
    this.barcode,
    this.category,
    this.buyPrice = 0,
    this.sellPrice = 0,
    this.stock = 0,
    this.minStock = 0,
    this.unit = 'قطعة',
    this.description,
    this.imageUrl,
    this.branchId,
    this.taxExempt = false,
    this.shelfCode,
    this.genericName,
    this.dosageForm,
    this.strength,
    this.kitchenStation,
    this.serviceKind,
    this.hasRecipe = false,
    this.onlineVisible,
    this.requiresPrescription = false,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final int? id;
  final String name;
  final String? barcode;
  final String? category;
  final double buyPrice;
  final double sellPrice;

  /// إجمالي المخزون على كل الفروع (مجموع product_stock).
  /// وعند التحميل لفرع محدد يُستبدل بمخزون ذلك الفرع.
  final double stock;
  final double minStock;
  final String unit;
  final String? description;

  /// رابط صورة المنتج أو Data URI يظهر في منيو الشبكة المحلية.
  final String? imageUrl;
  final int? branchId;

  /// هل المنتج معفى من ضريبة البيع؟ (لا تُحسب عليه ضريبة في الفاتورة.)
  final bool taxExempt;

  /// كود الرف في المخزن (اختياري) — يظهر على بطاقة المنتج في نقطة البيع.
  final String? shelfCode;

  /// الدواء: الاسم العلمي (المادة الفعالة) والشكل (أقراص، شراب...) والتركيز.
  final String? genericName;
  final String? dosageForm;
  final String? strength;

  /// المطعم: محطة التحضير في المطبخ (مشويات، مشروبات...).
  final String? kitchenStation;

  /// مكتبة المذاكرة: نوع الخدمة (wifi، drinks، breakfast، other).
  final String? serviceKind;

  /// وجبة ليها وصفة: المخزون بيتخصم من مكوناتها، مش منها هي.
  final bool hasRecipe;

  /// اختيار المحل للمتجر الأونلاين: true يظهر، false مخفي، null حسب النوع.
  final bool? onlineVisible;

  /// دواء بروشتة: ما بيظهرش للبيع أونلاين.
  final bool requiresPrescription;

  /// دواء (ليه اسم علمي أو شكل دوائي).
  bool get isMedicine => (genericName ?? '').trim().isNotEmpty || (dosageForm ?? '').trim().isNotEmpty || requiresPrescription;

  /// هل الصنف يتنشر في المتجر الأونلاين؟ الأدوية مخفية لحد ما المحل يختار،
  /// ودواء الروشتة ما بيتنشرش أبدًا.
  bool get publishOnline {
    if (requiresPrescription) return false;
    if (sellPrice <= 0) return false;
    return onlineVisible ?? !isMedicine;
  }
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  /// الخدمات (وحدة «خدمة» أو «اشتراك») بتتباع من غير مخزون.
  bool get isService => SaleItemDraft.serviceUnits.contains(unit.trim());
  /// صنف بيتعمل عند الطلب (وجبة في المطعم): بيتباع من غير مخزون.
  bool get madeToOrder => serviceKind == kMadeToOrder;

  /// له مخزون يتعد؟ الخدمات والفحوصات وخدمات المذاكرة (واي فاي، طباعة) لأ.
  bool get tracksStock => !isService && !hasRecipe && (serviceKind ?? '').trim().isEmpty;
  bool get isOutOfStock => tracksStock && stock <= 0;
  bool get isLowStock => tracksStock && stock > 0 && stock <= minStock;

  factory Product.fromMap(Map<String, dynamic> map) {
    final createdAt = parseDate(map['created_at']) ?? DateTime.now();
    return Product(
      id: parseIntOrNull(map['id']),
      name: (map['name'] as String?) ?? '',
      barcode: map['barcode'] as String?,
      category: map['category'] as String?,
      buyPrice: parseDouble(map['buy_price']),
      sellPrice: parseDouble(map['sell_price']),
      stock: parseDouble(map['stock']),
      minStock: parseDouble(map['min_stock']),
      unit: (map['unit'] as String?) ?? 'قطعة',
      description: map['description'] as String?,
      imageUrl: map['image_url'] as String?,
      branchId: parseIntOrNull(map['branch_id']),
      taxExempt: parseBool(map['tax_exempt']),
      shelfCode: map['shelf_code'] as String?,
      genericName: map['generic_name'] as String?,
      dosageForm: map['dosage_form'] as String?,
      strength: map['strength'] as String?,
      kitchenStation: map['kitchen_station'] as String?,
      serviceKind: map['service_kind'] as String?,
      hasRecipe: parseIntOrNull(map['has_recipe']) == 1,
      onlineVisible: map['online_visible'] == null ? null : parseBool(map['online_visible']),
      requiresPrescription: parseBool(map['requires_prescription']),
      createdAt: createdAt,
      updatedAt: parseDate(map['updated_at']) ?? createdAt,
      deletedAt: parseDate(map['deleted_at']),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        if (id != null) 'id': id,
        'name': name,
        'barcode': barcode,
        'category': category,
        'buy_price': buyPrice,
        'sell_price': sellPrice,
        'stock': stock,
        'min_stock': minStock,
        'unit': unit,
        'description': description,
        'image_url': imageUrl,
        'branch_id': branchId,
        'tax_exempt': taxExempt ? 1 : 0,
        'shelf_code': shelfCode,
        'generic_name': genericName,
        'dosage_form': dosageForm,
        'strength': strength,
        'kitchen_station': kitchenStation,
        'service_kind': serviceKind,
        'online_visible': onlineVisible == null ? null : (onlineVisible! ? 1 : 0),
        'requires_prescription': requiresPrescription ? 1 : 0,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
        'deleted_at': isoOrNull(deletedAt),
      };

  Product copyWith({
    String? name,
    String? barcode,
    String? category,
    double? buyPrice,
    double? sellPrice,
    double? stock,
    double? minStock,
    String? unit,
    String? description,
    String? imageUrl,
    int? branchId,
    bool? taxExempt,
    String? shelfCode,
    String? genericName,
    String? dosageForm,
    String? strength,
    String? kitchenStation,
    String? serviceKind,
    bool? onlineVisible,
    bool? requiresPrescription,
    bool? hasRecipe,
    DateTime? updatedAt,
  }) {
    return Product(
      id: id,
      name: name ?? this.name,
      barcode: barcode ?? this.barcode,
      category: category ?? this.category,
      buyPrice: buyPrice ?? this.buyPrice,
      sellPrice: sellPrice ?? this.sellPrice,
      stock: stock ?? this.stock,
      minStock: minStock ?? this.minStock,
      unit: unit ?? this.unit,
      description: description ?? this.description,
      imageUrl: imageUrl ?? this.imageUrl,
      branchId: branchId ?? this.branchId,
      taxExempt: taxExempt ?? this.taxExempt,
      shelfCode: shelfCode ?? this.shelfCode,
      genericName: genericName ?? this.genericName,
      dosageForm: dosageForm ?? this.dosageForm,
      strength: strength ?? this.strength,
      kitchenStation: kitchenStation ?? this.kitchenStation,
      serviceKind: serviceKind ?? this.serviceKind,
      onlineVisible: onlineVisible ?? this.onlineVisible,
      requiresPrescription: requiresPrescription ?? this.requiresPrescription,
      hasRecipe: hasRecipe ?? this.hasRecipe,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt,
    );
  }
}

class InventoryMovement {
  const InventoryMovement({
    this.id,
    required this.productId,
    required this.type,
    required this.quantity,
    required this.oldStock,
    required this.newStock,
    this.cost = 0,
    this.notes,
    this.branchId,
    this.userId,
    this.userName,
    required this.createdAt,
  });

  final int? id;
  final int productId;
  final String type;
  final double quantity;
  final double oldStock;
  final double newStock;
  final double cost;
  final String? notes;
  final int? branchId;

  /// المستخدم اللي عمل حركة المخزون.
  final int? userId;
  final String? userName;
  final DateTime createdAt;

  String get typeLabel {
    switch (type) {
      case 'purchase':
        return tr('move_purchase');
      case 'sale':
        return tr('move_sale');
      case 'adjustment':
        return tr('move_adjustment');
      case 'damage':
        return tr('move_damage');
      default:
        return type;
    }
  }

  factory InventoryMovement.fromMap(Map<String, dynamic> map) {
    return InventoryMovement(
      id: parseIntOrNull(map['id']),
      productId: parseInteger(map['product_id']),
      type: (map['type'] as String?) ?? '',
      quantity: parseDouble(map['quantity']),
      oldStock: parseDouble(map['old_stock']),
      newStock: parseDouble(map['new_stock']),
      cost: parseDouble(map['cost']),
      notes: map['notes'] as String?,
      branchId: parseIntOrNull(map['branch_id']),
      userId: parseIntOrNull(map['user_id']),
      userName: map['user_name'] as String?,
      createdAt: parseDate(map['created_at']) ?? DateTime.now(),
    );
  }
}
