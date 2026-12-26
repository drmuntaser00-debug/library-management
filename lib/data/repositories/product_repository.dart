import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import '../../models/product.dart';
import '../../services/security/branch_scope.dart';
import '../../utils/type_parsers.dart';
import '../data_exception.dart';
import '../database/app_database.dart';
import '../../services/security/current_actor.dart';
import '../../l10n/ui_strings.dart';

class ProductRepository {
  ProductRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.db;

  /// معرف الفرع الافتراضي (أول فرع)، ويُنشئ الفرع الرئيسي إن لم يوجد أي فرع.
  static Future<int> defaultBranchId(DatabaseExecutor db) async {
    final rows = await db.query(
      'branches',
      columns: <String>['id'],
      orderBy: 'id ASC',
      limit: 1,
    );
    if (rows.isNotEmpty) return parseInteger(rows.first['id']);
    final now = isoNow();
    return db.insert('branches', <String, Object?>{
      ...CurrentActor.columns,
      'name': 'الفرع الرئيسي',
      'code': 'MAIN',
      'is_active': 1,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<List<Product>> list({
    String? search,
    String? category,
    int? branchId,
    bool includeDeleted = false,
  }) async {
    final where = <String>[];
    final args = <Object?>[];
    if (!includeDeleted) where.add('deleted_at IS NULL');
    if (search != null && search.trim().isNotEmpty) {
      where.add('(name LIKE ? OR barcode LIKE ? OR category LIKE ? OR generic_name LIKE ?)');
      final term = '%${search.trim()}%';
      args.addAll(<Object?>[term, term, term, term]);
    }
    if (category != null && category.isNotEmpty) {
      where.add('category = ?');
      args.add(category);
    }
    // المنتجات كتالوج مشترك بين الفروع؛ عند اختيار فرع نعرض كل المنتجات
    // ونستبدل الكمية بمخزون ذلك الفرع من product_stock.
    final rows = await _db.query(
      'products',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args,
      orderBy: 'name ASC',
    );
    final withRecipe = <int>{
      for (final r in await _db.rawQuery('SELECT DISTINCT product_id FROM product_recipes WHERE deleted_at IS NULL'))
        parseInteger(r['product_id']),
    };
    final products = <Product>[
      for (final row in rows)
        if (withRecipe.contains(parseIntOrNull(row['id'])))
          Product.fromMap(row).copyWith(hasRecipe: true)
        else
          Product.fromMap(row),
    ];
    final effectiveBranch = BranchScope.effectiveBranchId(branchId);
    if (effectiveBranch == null) return products;
    final stockMap = await _stockMapForBranch(effectiveBranch);
    return products
        .map((p) => p.copyWith(stock: stockMap[p.id] ?? 0))
        .toList();
  }

  /// الأصناف اللي داخلة كمكونات في وصفة وجبة.
  Future<Set<int>> recipeIngredientIds() async => <int>{
        for (final r in await _db.rawQuery('SELECT DISTINCT ingredient_id FROM product_recipes WHERE deleted_at IS NULL'))
          parseInteger(r['ingredient_id']),
      };

  Future<Map<int, double>> _stockMapForBranch(int branchId) async {
    final rows = await _db.query(
      'product_stock',
      columns: <String>['product_id', 'quantity'],
      where: 'branch_id = ?',
      whereArgs: <Object?>[branchId],
    );
    return <int, double>{
      for (final row in rows)
        parseInteger(row['product_id']): parseDouble(row['quantity']),
    };
  }

  Future<double> stockForBranch(int productId, int branchId) async {
    final rows = await _db.query(
      'product_stock',
      columns: <String>['quantity'],
      where: 'product_id = ? AND branch_id = ?',
      whereArgs: <Object?>[productId, branchId],
      limit: 1,
    );
    if (rows.isEmpty) return 0;
    return parseDouble(rows.first['quantity']);
  }

  /// كمية المنتج موزعة على كل الفروع: branch_id -> quantity.
  Future<Map<int, double>> stockByBranch(int productId) async {
    final rows = await _db.query(
      'product_stock',
      columns: <String>['branch_id', 'quantity'],
      where: 'product_id = ?',
      whereArgs: <Object?>[productId],
    );
    return <int, double>{
      for (final row in rows)
        parseInteger(row['branch_id']): parseDouble(row['quantity']),
    };
  }

  Future<Product?> getById(int id) async {
    final rows = await _db.query(
      'products',
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Product.fromMap(rows.first);
  }

  Future<Product?> findByBarcode(String barcode, {int? branchId}) async {
    final value = barcode.trim();
    if (value.isEmpty) return null;
    final rows = await _db.query(
      'products',
      where: 'barcode = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[value],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final product = Product.fromMap(rows.first);
    final effectiveBranch = BranchScope.effectiveBranchId(branchId);
    if (effectiveBranch == null) return product;
    final stock = await stockForBranch(product.id!, effectiveBranch);
    return product.copyWith(stock: stock);
  }

  Future<Product> create({
    required String name,
    String? barcode,
    String? category,
    double buyPrice = 0,
    double sellPrice = 0,
    double stock = 0,
    double minStock = 0,
    String unit = 'قطعة',
    String? description,
    int? branchId,
    bool taxExempt = false,
    String? shelfCode,
    String? genericName,
    String? dosageForm,
    String? strength,
    String? kitchenStation,
    String? serviceKind,
  }) async {
    final trimmedName = name.trim();
    String? clean(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();
    if (trimmedName.isEmpty) throw const DataException('err_product_name_required');
    if (buyPrice < 0 || sellPrice < 0) throw const DataException('err_price_negative');
    if (stock < 0) throw const DataException('err_qty_negative');

    final scopedBranchId = BranchScope.resolveWritableBranch(branchId);
    final cleanShelf = (shelfCode == null || shelfCode.trim().isEmpty) ? null : shelfCode.trim();
    return _db.transaction<Product>((txn) async {
      final nowDate = DateTime.now();
      final now = nowDate.toIso8601String();
      final targetBranch = scopedBranchId ?? await defaultBranchId(txn);
      final id = await txn.insert('products', <String, Object?>{
        ...CurrentActor.columns,
        'name': trimmedName,
        'barcode': barcode?.trim(),
        'category': category?.trim(),
        'buy_price': buyPrice,
        'sell_price': sellPrice,
        'stock': stock,
        'min_stock': minStock,
        'unit': unit,
        'description': description?.trim(),
        'branch_id': targetBranch,
        'tax_exempt': taxExempt ? 1 : 0,
        'shelf_code': cleanShelf,
        'generic_name': clean(genericName),
        'dosage_form': clean(dosageForm),
        'strength': clean(strength),
        'kitchen_station': clean(kitchenStation),
        'service_kind': clean(serviceKind),
        'created_at': now,
        'updated_at': now,
      });
      await txn.insert(
        'product_stock',
        <String, Object?>{
          'product_id': id,
          'branch_id': targetBranch,
          'quantity': stock,
          'updated_at': now,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      if (stock > 0) {
        await txn.insert('inventory_movements', <String, Object?>{
          ...CurrentActor.columns,
          'product_id': id,
          'type': 'purchase',
          'quantity': stock,
          'old_stock': 0,
          'new_stock': stock,
          'cost': 0,
          'notes': tr('note_opening_stock'),
          'branch_id': targetBranch,
          'created_at': now,
        });
      }
      return Product(
        id: id,
        name: trimmedName,
        barcode: barcode?.trim(),
        category: category?.trim(),
        buyPrice: buyPrice,
        sellPrice: sellPrice,
        stock: stock,
        minStock: minStock,
        unit: unit,
        description: description?.trim(),
        branchId: targetBranch,
        taxExempt: taxExempt,
        shelfCode: cleanShelf,
        genericName: clean(genericName),
        dosageForm: clean(dosageForm),
        strength: clean(strength),
        kitchenStation: clean(kitchenStation),
        serviceKind: clean(serviceKind),
        createdAt: nowDate,
        updatedAt: nowDate,
      );
    });
  }

  /// تحديث بيانات المنتج فقط. المخزون يُدار عبر [adjustStock] لكل فرع.
  Future<Product> update(Product product) async {
    final id = product.id;
    if (id == null) throw const DataException('err_product_id_missing');
    final data = product.toMap()
      ..remove('id')
      ..remove('stock');
    data['updated_at'] = isoNow();
    await _db.update('products', data, where: 'id = ?', whereArgs: <Object?>[id]);
    return product.copyWith(updatedAt: DateTime.now());
  }

  /// اختيار المحل: الصنف يظهر في المتجر الأونلاين ولا لأ.
  Future<void> setOnlineVisible(int id, bool visible) async {
    await _db.update('products', <String, Object?>{'online_visible': visible ? 1 : 0, 'updated_at': isoNow()},
        where: 'id = ?', whereArgs: <Object?>[id]);
  }

  /// دواء بروشتة (بيتشال من المتجر الأونلاين تلقائيًا).
  Future<void> setRequiresPrescription(int id, bool value) async {
    await _db.update('products', <String, Object?>{'requires_prescription': value ? 1 : 0, 'updated_at': isoNow()},
        where: 'id = ?', whereArgs: <Object?>[id]);
  }

  Future<void> softDelete(int id) async {
    final now = isoNow();
    await _db.update(
      'products',
      <String, Object?>{'deleted_at': now, 'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  /// تعديل مخزون المنتج في فرع محدد (أو فرع المنتج الافتراضي).
  /// يُحدّث product_stock ثم يعيد حساب إجمالي products.stock.
  Future<Product> adjustStock({
    required int productId,
    required String type,
    required double quantity,
    double cost = 0,
    String? notes,
    int? branchId,
  }) async {
    if (quantity == 0) throw const DataException('err_qty_nonzero');
    final scopedBranchId = BranchScope.resolveWritableBranch(branchId);
    return _db.transaction<Product>((txn) async {
      final rows = await txn.query(
        'products',
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[productId],
        limit: 1,
      );
      if (rows.isEmpty) throw const DataException('err_product_not_found');
      final product = Product.fromMap(rows.first);
      final targetBranch = scopedBranchId ?? product.branchId ?? await defaultBranchId(txn);
      final oldStock = await _stockInTxn(txn, productId, targetBranch, fallback: product.stock);
      final newStock = math.max(0.0, oldStock + quantity);
      final nowDate = DateTime.now();
      final now = nowDate.toIso8601String();
      await txn.update(
        'product_stock',
        <String, Object?>{'quantity': newStock, 'updated_at': now},
        where: 'product_id = ? AND branch_id = ?',
        whereArgs: <Object?>[productId, targetBranch],
      );
      final totalStock = await _recomputeTotalStock(txn, productId, now);
      await txn.insert('inventory_movements', <String, Object?>{
        ...CurrentActor.columns,
        'product_id': productId,
        'type': type,
        'quantity': quantity,
        'old_stock': oldStock,
        'new_stock': newStock,
        'cost': cost,
        'notes': notes,
        'branch_id': targetBranch,
        'created_at': now,
      });
      return product.copyWith(stock: totalStock, updatedAt: nowDate);
    });
  }

  /// تعديل مخزون بنمط جاهز من شاشة المخزون:
  /// - receive: استلام كمية جديدة (حركة purchase).
  /// - remove: صرف/إخراج كمية من المخزون، ويُرفض لو أكبر من المتاح (حركة adjustment).
  /// - recount: جرد — يُسجَّل المخزون الفعلي المعدود [quantity] ويُحسب الفرق تلقائياً
  ///   (حركة adjustment بملاحظة فيها الكمية القديمة والجديدة).
  Future<Product> adjustStockByMode({
    required int productId,
    required String mode,
    required double quantity,
    String? notes,
    int? branchId,
  }) async {
    final normalized = mode.trim().toLowerCase();
    if (normalized != 'receive' && normalized != 'remove' && normalized != 'recount') {
      throw const DataException('err_stock_adjust_type');
    }
    if (!quantity.isFinite) throw const DataException('err_qty_invalid');
    if (normalized != 'recount' && quantity <= 0) {
      throw const DataException('err_qty_positive');
    }
    if (normalized == 'recount' && quantity < 0) {
      throw const DataException('err_counted_negative');
    }
    final scopedBranchId = BranchScope.resolveWritableBranch(branchId);
    final cleanNote = (notes == null || notes.trim().isEmpty) ? null : notes.trim();
    return _db.transaction<Product>((txn) async {
      final rows = await txn.query(
        'products',
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[productId],
        limit: 1,
      );
      if (rows.isEmpty) throw const DataException('err_product_not_found');
      final product = Product.fromMap(rows.first);
      final targetBranch = scopedBranchId ?? product.branchId ?? await defaultBranchId(txn);
      final oldStock = await _stockInTxn(txn, productId, targetBranch, fallback: product.stock);
      double delta;
      String movementType;
      String? savedNote;
      if (normalized == 'receive') {
        delta = quantity;
        movementType = 'purchase';
        savedNote = cleanNote ?? tr('note_stock_in');
      } else if (normalized == 'remove') {
        if (quantity > oldStock + 0.000001) {
          throw DataException('err_issue_more_than_stock', <String, Object>{'stock': oldStock.toStringAsFixed(0)});
        }
        delta = -quantity;
        movementType = 'adjustment';
        savedNote = cleanNote ?? tr('note_stock_out');
      } else {
        delta = quantity - oldStock;
        movementType = 'adjustment';
        final recountNote =
            tr('note_count_change', <String, Object>{'from': oldStock.toStringAsFixed(0), 'to': quantity.toStringAsFixed(0)});
        savedNote = cleanNote == null ? recountNote : '$cleanNote - $recountNote';
      }
      final nowDate = DateTime.now();
      final now = nowDate.toIso8601String();
      final newStock = math.max(0.0, oldStock + delta);
      if (delta.abs() > 0.000001) {
        await txn.update(
          'product_stock',
          <String, Object?>{'quantity': newStock, 'updated_at': now},
          where: 'product_id = ? AND branch_id = ?',
          whereArgs: <Object?>[productId, targetBranch],
        );
        await txn.insert('inventory_movements', <String, Object?>{
          ...CurrentActor.columns,
          'product_id': productId,
          'type': movementType,
          'quantity': delta,
          'old_stock': oldStock,
          'new_stock': newStock,
          'cost': 0,
          'notes': savedNote,
          'branch_id': targetBranch,
          'created_at': now,
        });
      }
      final totalStock = await _recomputeTotalStock(txn, productId, now);
      return product.copyWith(stock: totalStock, updatedAt: nowDate);
    });
  }

  /// يقرأ كمية المنتج في فرع، وينشئ الصف من products.stock لو كانت قاعدة بيانات قديمة.
  static Future<double> _stockInTxn(
    Transaction txn,
    int productId,
    int branchId, {
    double fallback = 0,
  }) async {
    final rows = await txn.query(
      'product_stock',
      columns: <String>['quantity'],
      where: 'product_id = ? AND branch_id = ?',
      whereArgs: <Object?>[productId, branchId],
      limit: 1,
    );
    if (rows.isNotEmpty) return parseDouble(rows.first['quantity']);
    final any = await txn.query(
      'product_stock',
      columns: <String>['id'],
      where: 'product_id = ?',
      whereArgs: <Object?>[productId],
      limit: 1,
    );
    final initial = any.isEmpty ? fallback : 0.0;
    await txn.insert(
      'product_stock',
      <String, Object?>{
        'product_id': productId,
        'branch_id': branchId,
        'quantity': initial,
        'updated_at': isoNow(),
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    return initial;
  }

  static Future<double> _recomputeTotalStock(
    Transaction txn,
    int productId,
    String now,
  ) async {
    final rows = await txn.rawQuery(
      'SELECT COALESCE(SUM(quantity), 0) AS total FROM product_stock WHERE product_id = ?',
      <Object?>[productId],
    );
    final total = parseDouble(rows.first['total']);
    await txn.update(
      'products',
      <String, Object?>{'stock': total, 'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[productId],
    );
    return total;
  }

  Future<List<InventoryMovement>> stockHistory(int productId, {int? branchId}) async {
    final where = <String>['product_id = ?'];
    final args = <Object?>[productId];
    final effectiveBranch = BranchScope.effectiveBranchId(branchId);
    if (effectiveBranch != null) {
      where.add('(branch_id = ? OR branch_id IS NULL)');
      args.add(effectiveBranch);
    }
    final rows = await _db.query(
      'inventory_movements',
      where: where.join(' AND '),
      whereArgs: args,
      orderBy: 'created_at DESC',
    );
    return rows.map(InventoryMovement.fromMap).toList();
  }

  Future<List<String>> categories() async {
    final rows = await _db.rawQuery(
      "SELECT DISTINCT category FROM products WHERE deleted_at IS NULL AND category IS NOT NULL AND category <> '' ORDER BY category ASC",
    );
    return rows
        .map((row) => (row['category'] as String?) ?? '')
        .where((e) => e.isNotEmpty)
        .toList();
  }

  Future<Map<String, dynamic>> inventoryStats({int? branchId}) async {
    final products = await list(branchId: branchId);
    double totalValue = 0;
    int lowStockCount = 0;
    int outOfStockCount = 0;
    final lowStockProducts = <Product>[];
    final outOfStockProducts = <Product>[];

    for (final product in products) {
      if (!product.tracksStock) continue;
      totalValue += product.stock * product.buyPrice;
      if (product.stock <= 0) {
        outOfStockCount++;
        outOfStockProducts.add(product);
      } else if (product.stock <= product.minStock) {
        lowStockCount++;
        lowStockProducts.add(product);
      }
    }

    return <String, dynamic>{
      'success': true,
      'totalProducts': products.length,
      'totalInventoryValue': totalValue,
      'lowStockCount': lowStockCount,
      'outOfStockCount': outOfStockCount,
      'lowStockProducts': lowStockProducts,
      'outOfStockProducts': outOfStockProducts,
    };
  }
}
