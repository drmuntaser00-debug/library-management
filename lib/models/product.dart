import 'sale.dart';
import '../utils/type_parsers.dart';
import '../l10n/ui_strings.dart';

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
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  /// الخدمات (وحدة «خدمة» أو «اشتراك») بتتباع من غير مخزون.
  bool get isService => SaleItemDraft.serviceUnits.contains(unit.trim());
  bool get isOutOfStock => !isService && stock <= 0;
  bool get isLowStock => !isService && stock > 0 && stock <= minStock;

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
