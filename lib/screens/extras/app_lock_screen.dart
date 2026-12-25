import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:provider/provider.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/settings_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/extras_v5_strings.dart';
import '../../services/platform/desktop_platform.dart';
import '../../services/security/app_lock_service.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_text_field.dart';
import '../home_shell.dart';

/// شاشة قفل التطبيق: رقم PIN أو بصمة الجهاز قبل الدخول.
class AppLockScreen extends StatefulWidget {
  const AppLockScreen({super.key});

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  final TextEditingController _pinController = TextEditingController();
  final LocalAuthentication _auth = LocalAuthentication();
  late final AppLockService _lock;
  String? _error;
  bool _biometricAvailable = false;
  bool _checking = true;

  @override
  void initState() {
    super.initState();
    _lock = AppLockService(context.read<SettingsRepository>());
    _init();
  }

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    var biometrics = false;
    try {
      biometrics = supportsBiometricAuth &&
          await _auth.isDeviceSupported() &&
          await _auth.canCheckBiometrics;
    } catch (_) {
      biometrics = false;
    }
    final allowed = await _lock.biometricEnabled();
    if (!mounted) return;
    setState(() {
      _biometricAvailable = biometrics && allowed;
      _checking = false;
    });
    if (_biometricAvailable) await _unlockWithBiometrics();
  }

  void _entered() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const HomeShell()),
    );
  }

  Future<void> _unlockWithBiometrics() async {
    final strings = context.s;
    try {
      final ok = await _auth.authenticate(
        localizedReason: v5Text(strings, 'x5_lock_title'),
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
          useErrorDialogs: true,
        ),
      );
      if (ok) _entered();
    } catch (_) {}
  }

  Future<void> _unlockWithPin() async {
    final strings = context.s;
    final ok = await _lock.verifyPin(_pinController.text.trim());
    if (!mounted) return;
    if (ok) {
      _entered();
      return;
    }
    setState(() => _error = v5Text(strings, 'x5_lock_wrong_pin'));
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Icon(Icons.lock_outline, size: 64, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  v5Text(strings, 'x5_lock_title'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: AppSpacing.lg),
                AppTextField(
                  controller: _pinController,
                  label: v5Text(strings, 'x5_lock_enter_pin'),
                  icon: Icons.pin_outlined,
                  obscure: true,
                  keyboardType: TextInputType.number,
                  onSubmitted: (_) => _unlockWithPin(),
                ),
                if (_error != null) ...<Widget>[
                  const SizedBox(height: AppSpacing.sm),
                  Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
                const SizedBox(height: AppSpacing.lg),
                ElevatedButton(
                  onPressed: _checking ? null : _unlockWithPin,
                  child: Text(v5Text(strings, 'x5_lock_unlock')),
                ),
                if (_biometricAvailable) ...<Widget>[
                  const SizedBox(height: AppSpacing.sm),
                  OutlinedButton.icon(
                    onPressed: _unlockWithBiometrics,
                    icon: const Icon(Icons.fingerprint),
                    label: Text(v5Text(strings, 'x5_lock_use_biometric')),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
