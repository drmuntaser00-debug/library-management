import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/services/sync/hub_client_mode.dart';

PendingSyncChange _change(String entity, String id, String op, DateTime at,
    {Map<String, dynamic> data = const <String, dynamic>{}}) {
  return PendingSyncChange(
    entity: entity,
    entityId: id,
    operation: op,
    data: data,
    updatedAt: at,
  );
}

void main() {
  test('config encodes and decodes', () {
    const config = HubClientConfig(
      mode: HubDeviceMode.client,
      hubUrl: 'http://192.168.1.10:8080',
      token: 'abc',
      username: 'cashier1',
      role: 'cashier',
    );
    final decoded = HubClientConfig.decode(config.encode());
    expect(decoded.mode, HubDeviceMode.client);
    expect(decoded.hubUrl, 'http://192.168.1.10:8080');
    expect(decoded.token, 'abc');
    expect(decoded.username, 'cashier1');
    expect(decoded.isClient, isTrue);
    expect(decoded.isConfigured, isTrue);
    expect(HubClientConfig.decode('bad').mode, HubDeviceMode.standalone);
    expect(const HubClientConfig().isConfigured, isFalse);
  });

  test('queue keeps only the latest change per record', () async {
    final storage = MemoryHubQueueStorage();
    final queue = HubPendingQueue(storage);
    final at = DateTime(2026, 12, 24, 9, 0);
    await queue.enqueue(_change('sales', '12', 'insert', at, data: <String, dynamic>{'total': 10}));
    await queue.enqueue(_change('sales', '12', 'update', at.add(const Duration(minutes: 1)),
        data: <String, dynamic>{'total': 25}));
    await queue.enqueue(_change('products', '7', 'update', at, data: <String, dynamic>{'stock': 3}));

    final pending = await queue.pending();
    expect(pending.length, 2);
    final sale = pending.firstWhere((c) => c.entity == 'sales');
    expect(sale.operation, 'update');
    expect(sale.data['total'], 25);
    expect(await queue.count(), 2);
  });

  test('queue persists across instances and respects the cap', () async {
    final storage = MemoryHubQueueStorage();
    final queue = HubPendingQueue(storage, maxEntries: 3);
    final at = DateTime(2026, 12, 24, 9, 0);
    for (var i = 0; i < 5; i++) {
      await queue.enqueue(_change('sales', '$i', 'insert', at));
    }
    final reloaded = HubPendingQueue(storage, maxEntries: 3);
    final pending = await reloaded.pending();
    expect(pending.length, 3);
    expect(pending.map((c) => c.entityId).toList(), <String>['2', '3', '4']);
  });

  test('flush clears on success and keeps the queue on failure', () async {
    final storage = MemoryHubQueueStorage();
    final queue = HubPendingQueue(storage);
    final at = DateTime(2026, 12, 24, 9, 0);
    await queue.enqueue(_change('sales', '1', 'insert', at));
    await queue.enqueue(_change('sales', '2', 'insert', at));

    // Hub unreachable: nothing is lost.
    var failed = false;
    final sentWhileOffline = await queue.flush((batch) async {
      failed = true;
      throw Exception('offline');
    });
    expect(failed, isTrue);
    expect(sentWhileOffline, 0);
    expect(await queue.count(), 2);

    // Back online: all pending changes are sent then cleared.
    List<PendingSyncChange>? sent;
    final sentCount = await queue.flush((batch) async {
      sent = batch;
    });
    expect(sentCount, 2);
    expect(sent?.length, 2);
    expect(await queue.count(), 0);
  });

  test('removeIdentity removes only the matching record', () async {
    final storage = MemoryHubQueueStorage();
    final queue = HubPendingQueue(storage);
    final at = DateTime(2026, 12, 24, 9, 0);
    await queue.enqueue(_change('sales', '1', 'insert', at));
    await queue.enqueue(_change('sales', '2', 'insert', at));
    await queue.removeIdentity('sales', '1');
    final pending = await queue.pending();
    expect(pending.length, 1);
    expect(pending.first.entityId, '2');
  });
}
