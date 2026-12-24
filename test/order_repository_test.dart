import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/order_repository.dart';
import 'package:library_management/data/repositories/product_repository.dart';
import 'package:library_management/data/repositories/restaurant_table_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase database;
  late OrderRepository orderRepository;
  late ProductRepository productRepository;
  late RestaurantTableRepository tableRepository;

  setUp(() async {
    database = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    orderRepository = OrderRepository(database);
    productRepository = ProductRepository(database);
    tableRepository = RestaurantTableRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  test('customer order is saved as new with computed total and can change status', () async {
    final product = await productRepository.create(name: 'برجر', sellPrice: 50, stock: 10);
    final drink = await productRepository.create(name: 'كولا', sellPrice: 15, stock: 10);
    final table = await tableRepository.create(number: '5', name: 'شرفة');

    final order = await orderRepository.createCustomerOrder(
      tableId: table.id,
      customerName: 'أحمد',
      notes: 'بدون بصل',
      items: <OrderItemInput>[
        OrderItemInput(productId: product.id!, quantity: 2),
        OrderItemInput(productId: drink.id!, quantity: 1),
      ],
    );
    expect(order.id, isNotNull);
    expect(order.orderStatus, 'new');
    expect(order.orderType, 'dine_in');
    expect(order.tableId, table.id);
    expect(order.totalAmount, closeTo(115, 0.001));
    expect(order.paidAmount, 0);
    expect(order.invoiceNumber, startsWith('ORD-'));

    final items = await orderRepository.itemsForOrder(order.id!);
    expect(items.length, 2);

    final active = await orderRepository.listOrders(activeOnly: true);
    expect(active.any((s) => s.id == order.id), isTrue);

    await orderRepository.updateOrderStatus(order.id!, 'preparing');
    var updated = await orderRepository.getOrder(order.id!);
    expect(updated!.orderStatus, 'preparing');

    await orderRepository.updateOrderStatus(order.id!, 'served');
    updated = await orderRepository.getOrder(order.id!);
    expect(updated!.orderStatus, 'served');
    expect(updated.status, 'completed');

    final activeAfter = await orderRepository.listOrders(activeOnly: true);
    expect(activeAfter.any((s) => s.id == order.id), isFalse);
  });

  test('order rejects empty items and ignores unknown products', () async {
    await expectLater(
      orderRepository.createCustomerOrder(items: const <OrderItemInput>[]),
      throwsA(isA<Exception>()),
    );
    await expectLater(
      orderRepository.createCustomerOrder(
        items: const <OrderItemInput>[OrderItemInput(productId: 9999, quantity: 1)],
      ),
      throwsA(isA<Exception>()),
    );
  });
}
