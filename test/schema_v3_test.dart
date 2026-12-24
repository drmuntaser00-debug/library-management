import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/database/database_schema.dart';
import 'package:library_management/data/repositories/branch_repository.dart';
import 'package:library_management/data/repositories/product_batch_repository.dart';
import 'package:library_management/data/repositories/product_repository.dart';
import 'package:library_management/data/repositories/restaurant_table_repository.dart';
import 'package:library_management/data/repositories/sales_repository.dart';
import 'package:library_management/models/models.dart';
import 'package:library_management/services/backup/backup_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase database;
  late BranchRepository branchRepository;
  late ProductRepository productRepository;
  late ProductBatchRepository batchRepository;
  late RestaurantTableRepository tableRepository;
  late SalesRepository salesRepository;

  setUp(() async {
    database = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    branchRepository = BranchRepository(database);
    productRepository = ProductRepository(database);
    batchRepository = ProductBatchRepository(database);
    tableRepository = RestaurantTableRepository(database);
    salesRepository = SalesRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  Future<int> mainBranchId() async => (await branchRepository.list()).first.id!;

  test('schema is version 3 and seeds product_stock for new products', () async {
    expect(DatabaseSchema.version, greaterThanOrEqualTo(3));
    final mainId = await mainBranchId();
    final product = await productRepository.create(name: 'منتج', stock: 10, sellPrice: 20);
    expect(await productRepository.stockForBranch(product.id!, mainId), 10);
    expect(BackupService.tables.contains('product_stock'), isTrue);
    expect(BackupService.tables.contains('product_batches'), isTrue);
    expect(BackupService.tables.contains('restaurant_tables'), isTrue);
  });

  test('stock is tracked per branch and totals are recomputed', () async {
    final mainId = await mainBranchId();
    final branch = await branchRepository.create(name: 'فرع ثاني', code: 'B2');
    final product = await productRepository.create(name: 'قلم', stock: 10, sellPrice: 5);

    await productRepository.adjustStock(
      productId: product.id!,
      type: 'purchase',
      quantity: 5,
      branchId: branch.id,
    );
    expect(await productRepository.stockForBranch(product.id!, mainId), 10);
    expect(await productRepository.stockForBranch(product.id!, branch.id!), 5);
    expect((await productRepository.getById(product.id!))!.stock, 15);

    final sale = await salesRepository.createSale(
      items: <SaleItemDraft>[
        SaleItemDraft(productId: product.id!, productName: 'قلم', quantity: 3, unitPrice: 5),
      ],
      paidAmount: 15,
      branchId: branch.id,
    );
    expect(sale.orderType, 'dine_in');
    expect(await productRepository.stockForBranch(product.id!, branch.id!), 2);
    expect(await productRepository.stockForBranch(product.id!, mainId), 10);
    expect((await productRepository.getById(product.id!))!.stock, 12);

    final branchList = await productRepository.list(branchId: branch.id);
    expect(branchList.first.stock, 2);
    final allList = await productRepository.list();
    expect(allList.first.stock, 12);

    final history = await productRepository.stockHistory(product.id!, branchId: branch.id);
    expect(history, isNotEmpty);
    expect(history.first.branchId, branch.id);
  });

  test('sale rejects quantities above the branch stock', () async {
    final branch = await branchRepository.create(name: 'فرع', code: 'B3');
    final product = await productRepository.create(name: 'دفتر', stock: 4, sellPrice: 10);
    await expectLater(
      salesRepository.createSale(
        items: <SaleItemDraft>[
          SaleItemDraft(productId: product.id!, productName: 'دفتر', quantity: 5, unitPrice: 10),
        ],
        paidAmount: 0,
        branchId: branch.id,
      ),
      throwsA(isA<Exception>()),
    );
    expect((await productRepository.getById(product.id!))!.stock, 4);
  });

  test('product batches add stock, list near expiry and are consumed FIFO', () async {
    final product = await productRepository.create(name: 'دواء', stock: 0, sellPrice: 30);
    final now = DateTime.now();
    await batchRepository.addBatch(
      productId: product.id!,
      batchNo: 'A1',
      expiryDate: now.add(const Duration(days: 20)),
      quantity: 10,
    );
    await batchRepository.addBatch(
      productId: product.id!,
      batchNo: 'B1',
      expiryDate: now.add(const Duration(days: 5)),
      quantity: 10,
    );
    expect((await productRepository.getById(product.id!))!.stock, 20);

    final near = await batchRepository.nearExpiry(withinDays: 30);
    expect(near.length, 2);
    expect(near.first.batchNo, 'B1');
    expect(near.first.productName, 'دواء');

    await salesRepository.createSale(
      items: <SaleItemDraft>[
        SaleItemDraft(productId: product.id!, productName: 'دواء', quantity: 6, unitPrice: 30),
      ],
      paidAmount: 180,
    );
    final batches = await batchRepository.listForProduct(product.id!, availableOnly: true);
    final b1 = batches.firstWhere((b) => b.batchNo == 'B1');
    final a1 = batches.firstWhere((b) => b.batchNo == 'A1');
    expect(b1.quantity, 4);
    expect(a1.quantity, 10);
  });

  test('restaurant tables CRUD, status and order fields on sales', () async {
    final branchId = await mainBranchId();
    final table = await tableRepository.create(number: '5', name: 'شرفة', capacity: 6, branchId: branchId);
    expect(table.id, isNotNull);
    expect((await tableRepository.list()).length, 1);

    await tableRepository.setStatus(table.id!, 'occupied');
    expect((await tableRepository.list()).first.status, 'occupied');

    final product = await productRepository.create(name: 'برجر', stock: 10, sellPrice: 50);
    final sale = await salesRepository.createSale(
      items: <SaleItemDraft>[
        SaleItemDraft(productId: product.id!, productName: 'برجر', quantity: 1, unitPrice: 50),
      ],
      paidAmount: 50,
      tableId: table.id,
      orderType: 'dine_in',
      branchId: branchId,
    );
    expect(sale.tableId, table.id);
    expect(sale.orderStatus, 'completed');

    await salesRepository.updateOrderStatus(sale.id!, 'preparing');
    final sales = await salesRepository.listSales();
    expect(sales.first.orderStatus, 'preparing');

    await tableRepository.softDelete(table.id!);
    expect(await tableRepository.list(), isEmpty);
  });
}
