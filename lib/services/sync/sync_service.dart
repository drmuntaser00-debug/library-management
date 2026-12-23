import 'dart:async';

/// حالة المزامنة مع الخدمة السحابية (ستُفعَّل في المرحلة القادمة).
enum SyncState { disabled, idle, syncing, done, error }

/// عقد مصدر البيانات البعيد. أي مزود مستقبلي (REST، Supabase، ...) ينفذ هذه الواجهة
/// ولا تحتاج الشاشات أو المستودعات إلى أي تعديل.
abstract class RemoteDataSource {
  Future<void> pushChanges(List<Map<String, dynamic>> changes);
  Future<List<Map<String, dynamic>>> pullChanges({required DateTime since});
}

/// تنفيذ محلي فارغ: التطبيق يعمل بدون إنترنت ولا يتصل بأي خادم.
class NoopRemoteDataSource implements RemoteDataSource {
  const NoopRemoteDataSource();

  @override
  Future<void> pushChanges(List<Map<String, dynamic>> changes) async {}

  @override
  Future<List<Map<String, dynamic>>> pullChanges({required DateTime since}) async =>
      const <Map<String, dynamic>>[];
}

/// خدمة المزامنة التي تستدعيها الواجهات لاحقاً فقط عند إضافة RemoteDataSource حقيقي.
abstract class SyncService {
  bool get isEnabled;
  SyncState get state;
  Stream<SyncState> get stateChanges;
  Future<void> syncNow();
}

class NoopSyncService implements SyncService {
  const NoopSyncService();

  @override
  bool get isEnabled => false;

  @override
  SyncState get state => SyncState.disabled;

  @override
  Stream<SyncState> get stateChanges => const Stream<SyncState>.empty();

  @override
  Future<void> syncNow() async {}
}
