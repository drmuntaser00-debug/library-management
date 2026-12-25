import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/settings_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/extras_v5_strings.dart';
import '../../services/platform/desktop_platform.dart';
import '../../services/security/app_lock_service.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_page.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/confirm_dialog.dart';

/// إعدادات قفل التطبيق: تفعيل PIN واختيار البصمة.
class AppLockSettingsScreen extends StatefulWidget {
  const AppLockSettingsScreen({super.key});

  @override
  State<AppLockSettingsScreen> createState() => _AppLockSettingsScreenState();
}

class _AppLockSettingsScreenState extends State<AppLockSettingsScreen> {
  late final AppLockService _lock;
  final LocalAuthentication _auth = LocalAuthentication();
  bool _loading = true;
  bool _enabled = false;
  bool _biometricEnabled = false;
  bool _biometricAvailable = false;

  @override
  void initState() {
    super.initState();
    _lock = AppLockService(context.read<SettingsRepository>());
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    final enabled = await _lock.isEnabled();
    final biometric = await _lock.biometricEnabled();
    var available = false;
    try {
      available = supportsBiometricAuth &&
          await _auth.isDeviceSupported() &&
          await _auth.canCheckBiometrics;
    } catch (_) {
      available = false;
    }
    if (!mounted) return;
    setState(() {
      _enabled = enabled;
      _biometricEnabled = biometric;
      _biometricAvailable = available;
      _loading = false;
    });
  }

  Future<void> _enable() async {
    final strings = context.s;
    final pinController = TextEditingController();
    final confirmController = TextEditingController();
    String? error;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(v5Text(strings, 'x5_lock_title')),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                AppTextField(
                  controller: pinController,
                  label: v5Text(strings, 'x5_lock_pin'),
                  icon: Icons.pin_outlined,
                  obscure: true,
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  controller: confirmController,
                  label: v5Text(strings, 'x5_lock_pin_confirm'),
                  icon: Icons.pin_outlined,
                  obscure: true,
                  keyboardType: TextInputType.number,
                ),
                if (error != null) ...<Widget>[
                  const SizedBox(height: AppSpacing.sm),
                  Text(error!, style: TextStyle(color: Theme.of(dialogContext).colorScheme.error)),
                ],
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(strings.t('cancel')),
            ),
            ElevatedButton(
              onPressed: () {
                final pin = pinController.text.trim();
                if (pin.length != 4 || int.tryParse(pin) == null) {
                  setDialogState(() => error = v5Text(strings, 'x5_lock_pin_length'));
                  return;
                }
                if (pin != confirmController.text.trim()) {
                  setDialogState(() => error = v5Text(strings, 'x5_lock_pin_mismatch'));
                  return;
                }
                Navigator.pop(dialogContext, true);
              },
              child: Text(strings.t('save')),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;
    await _lock.setPin(pinController.text.trim());
    if (!mounted) return;
    showAppSnackBar(context, v5Text(strings, 'x5_lock_saved'), type: AppSnackType.success);
    await _load();
  }

  Future<void> _disable() async {
    final strings = context.s;
    final confirmed = await showConfirmDialog(
      context,
      title: v5Text(strings, 'x5_lock_settings_title'),
      message: v5Text(strings, 'x5_lock_disable_confirm'),
      confirmLabel: strings.t('confirm'),
      cancelLabel: strings.t('cancel'),
      danger: true,
    );
    if (!confirmed || !mounted) return;
    await _lock.disable();
    if (!mounted) return;
    showAppSnackBar(context, strings.t('saved_success'), type: AppSnackType.success);
    await _load();
  }

  Future<void> _toggleBiometric(bool value) async {
    final strings = context.s;
    if (value && !_biometricAvailable) {
      showAppSnackBar(context, v5Text(strings, 'x5_lock_not_supported'), type: AppSnackType.warning);
      return;
    }
    await _lock.setBiometric(value);
    if (!mounted) return;
    setState(() => _biometricEnabled = value);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    return AppPage(
      title: v5Text(strings, 'x5_lock_settings_title'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: <Widget>[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(v5Text(strings, 'x5_lock_enabled')),
                  subtitle: Text(
                    _enabled ? v5Text(strings, 'x5_lock_configured') : v5Text(strings, 'x5_lock_enter_pin'),
                  ),
                  value: _enabled,
                  onChanged: (value) => value ? _enable() : _disable(),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(v5Text(strings, 'x5_lock_biometric')),
                  subtitle: Text(
                    _biometricAvailable
                        ? v5Text(strings, 'x5_lock_use_biometric')
                        : v5Text(strings, 'x5_lock_not_supported'),
                  ),
                  value: _biometricEnabled,
                  onChanged: _enabled ? _toggleBiometric : null,
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  v5Text(strings, 'x5_hub_lock_sub'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
    );
  }
}
