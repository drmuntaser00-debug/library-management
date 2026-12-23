/// إعدادات المزامنة: معطلة افتراضياً ولا يتصل التطبيق بأي سيرفر إلا بعد التفعيل وضبط العنوان.
class SyncConfig {
  const SyncConfig({
    this.enabled = false,
    this.serverUrl = '',
    this.token = '',
  });

  final bool enabled;
  final String serverUrl;
  final String token;

  bool get isConfigured => enabled && serverUrl.trim().isNotEmpty;
}
