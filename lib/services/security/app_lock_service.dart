import '../../data/repositories/settings_repository.dart';
import 'password_hasher.dart';

/// قفل التطبيق: رقم PIN مشفّر بـ SHA-256 مع ملح، واختيارياً يُفتح ببصمة الجهاز.
class AppLockService {
  AppLockService(this._settings);

  final SettingsRepository _settings;

  static const String enabledKey = 'app_lock_enabled';
  static const String biometricKey = 'app_lock_biometric';
  static const String saltKey = 'app_lock_pin_salt';
  static const String hashKey = 'app_lock_pin_hash';

  Future<bool> isEnabled() async {
    final enabled = await _settings.getBool(enabledKey, fallback: false);
    if (!enabled) return false;
    return hasPin();
  }

  Future<bool> biometricEnabled() => _settings.getBool(biometricKey, fallback: false);

  Future<bool> hasPin() async => (await _settings.getString(hashKey)).isNotEmpty;

  /// حفظ رقم PIN جديد وتفعيل القفل.
  Future<void> setPin(String pin) async {
    final salt = PasswordHasher.generateSalt();
    final hash = PasswordHasher.hash(pin, salt);
    await _settings.setValues(<String, String>{
      saltKey: salt,
      hashKey: hash,
      enabledKey: '1',
    });
  }

  Future<bool> verifyPin(String pin) async {
    final salt = await _settings.getString(saltKey);
    final hash = await _settings.getString(hashKey);
    if (salt.isEmpty || hash.isEmpty) return false;
    return PasswordHasher.verify(pin, salt, hash);
  }

  Future<void> setBiometric(bool value) async {
    await _settings.setValue(biometricKey, value ? '1' : '0');
  }

  Future<void> disable() async {
    await _settings.setValues(<String, String>{
      enabledKey: '0',
      biometricKey: '0',
      saltKey: '',
      hashKey: '',
    });
  }
}
