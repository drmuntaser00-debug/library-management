import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/database/app_database.dart';
import 'package:library_management/data/repositories/reminder_repository.dart';
import 'package:library_management/models/custom_reminder.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase database;
  late ReminderRepository repository;

  setUp(() async {
    database = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    repository = ReminderRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  test('schema v6 creates the reminder tables', () async {
    final tables = await database.db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' "
      "AND name IN ('custom_reminders', 'notification_history')",
    );
    expect(tables.length, 2);
  });

  test('custom reminders can be created, edited, toggled and deleted', () async {
    final now = DateTime(2026, 12, 24, 14, 0);
    final saved = await repository.saveCustomReminder(
      CustomReminder(
        title: 'اتصال بالمورد',
        body: 'تأكيد الطلب',
        remindAt: DateTime(2026, 12, 25, 10, 0),
        repeat: 'weekly',
        createdAt: now,
        updatedAt: now,
      ),
    );
    expect(saved.id, isNotNull);
    expect(saved.enabled, isTrue);

    final edited = await repository.saveCustomReminder(
      saved.copyWith(title: 'اتصال بالمورد الجديد', repeat: 'daily'),
    );
    expect(edited.title, 'اتصال بالمورد الجديد');
    expect(edited.repeat, 'daily');

    await repository.setCustomReminderEnabled(saved.id!, false);
    var list = await repository.listCustomReminders();
    expect(list.length, 1);
    expect(list.first.enabled, isFalse);

    await repository.deleteCustomReminder(saved.id!);
    list = await repository.listCustomReminders();
    expect(list, isEmpty);
  });

  test('history records each reminder once and tracks unread state', () async {
    final at = DateTime(2026, 12, 24, 9, 0);
    for (var i = 0; i < 2; i++) {
      await repository.recordHistory(
        sourceKey: 'cheque:5',
        kind: 'cheques',
        title: 'شيك مستحق',
        body: 'شيك من أحمد',
        target: 'cheques',
        scheduledAt: at,
      );
    }
    await repository.recordHistory(
      sourceKey: 'stock',
      kind: 'stock',
      title: 'تنبيه المخزون',
      body: '2 صنف تحت الحد',
      target: 'inventory',
      scheduledAt: DateTime(2026, 12, 23, 9, 0),
    );

    final history = await repository.listHistory();
    expect(history.length, 2);
    expect(history.first.sourceKey, 'cheque:5');
    expect(await repository.unreadHistoryCount(), 2);

    final recorded = await repository.recordedKeys();
    expect(recorded.contains('cheque:5|${at.toIso8601String()}'), isTrue);

    await repository.markRead(history.first.id!);
    expect(await repository.unreadHistoryCount(), 1);
    expect((await repository.listHistory()).first.isRead, isTrue);

    await repository.markAllRead();
    expect(await repository.unreadHistoryCount(), 0);
  });

  test('old history rows are pruned', () async {
    await repository.recordHistory(
      sourceKey: 'old',
      kind: 'cheques',
      title: 'قديم',
      body: '',
      target: 'cheques',
      scheduledAt: DateTime.now().subtract(const Duration(days: 60)),
    );
    await repository.recordHistory(
      sourceKey: 'new',
      kind: 'cheques',
      title: 'جديد',
      body: '',
      target: 'cheques',
      scheduledAt: DateTime.now(),
    );
    await repository.pruneHistory(keepDays: 30);
    final history = await repository.listHistory();
    expect(history.length, 1);
    expect(history.first.sourceKey, 'new');
  });
}
