import 'package:flutter/foundation.dart';

import '../data/repositories/settings_repository.dart';
import '../services/licensing/license_plans.dart';

/// حالة الترخيص المحلي: تحميل الكود وتاريخ أول تشغيل وتفعيل الأكواد.
class LicenseController extends ChangeNotifier {
  LicenseController(this._settingsRepository);

  final SettingsRepository _settingsRepository;

  static const String kCodeKey = 'license_code';
  static const String kFirstRunKey = 'license_first_run_at';

  LicenseState state = LicenseEvaluator.evaluate(code: '', now: DateTime.now());

  Future<void> load({DateTime? now}) async {
    final at = now ?? DateTime.now();
    try {
      var firstRun = await _settingsRepository.getString(kFirstRunKey, fallback: '');
      if (firstRun.trim().isEmpty) {
        firstRun = at.toIso8601String();
        await _settingsRepository.setValue(kFirstRunKey, firstRun);
      }
      final code = await _settingsRepository.getString(kCodeKey, fallback: '');
      state = LicenseEvaluator.evaluate(
        code: code,
        firstRunAt: DateTime.tryParse(firstRun),
        now: at,
      );
    } catch (_) {
      state = LicenseEvaluator.evaluate(code: '', now: at);
    }
    notifyListeners();
  }

  Future<LicenseCodeResult> activate(String raw) async {
    final result = LicenseCodes.parse(raw, now: DateTime.now());
    if (result.valid) {
      await _settingsRepository.setValue(kCodeKey, raw.trim().toUpperCase());
      await load();
    }
    return result;
  }
}
