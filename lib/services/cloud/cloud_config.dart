/// إعدادات المنصة الأونلاين (Appwrite Cloud). القيم دي مش سرية: عنوان المشروع
/// ورقمه بيتحطوا في أي تطبيق عميل. ينفع تتغير وقت البناء بـ --dart-define.
class CloudConfig {
  CloudConfig._();

  static const String endpoint = String.fromEnvironment(
    'APPWRITE_ENDPOINT',
    defaultValue: 'https://fra.cloud.appwrite.io/v1',
  );

  static const String projectId = String.fromEnvironment(
    'APPWRITE_PROJECT_ID',
    defaultValue: '6b2ed83d000aab747361',
  );

  /// قاعدة البيانات والجداول (معرّفة في appwrite.config.json في جذر المشروع).
  static const String databaseId = 'platform';
  static const String syncTable = 'sync_rows';
  static const String plansTable = 'tenant_plans';

  /// مدة التجربة المجانية لأي محل جديد.
  static const int trialDays = 14;

  /// كل قد إيه الجهاز بيزامن مع السحابة وهو شغال.
  static const Duration autoSyncInterval = Duration(minutes: 2);
}
