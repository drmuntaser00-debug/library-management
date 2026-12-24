import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/settings_repository.dart';
import '../l10n/app_strings.dart';
import '../services/security/app_lock_service.dart';
import '../state/auth_state.dart';
import 'extras/app_lock_screen.dart';
import 'home_shell.dart';

/// شاشة البداية: تستعيد الجلسة ثم تنتقل إلى الهيكل الرئيسي أو شاشة القفل.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..forward();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    await context.read<AuthState>().restoreSession();
    var locked = false;
    try {
      final lock = AppLockService(context.read<SettingsRepository>());
      locked = await lock.isEnabled();
    } catch (_) {
      locked = false;
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => locked ? const AppLockScreen() : const HomeShell()),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final strings = context.s;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[scheme.primary, scheme.primary.withOpacity(0.75)],
          ),
        ),
        child: Center(
          child: FadeTransition(
            opacity: _controller,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 104,
                  height: 104,
                  decoration: BoxDecoration(
                    color: scheme.onPrimary,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Icon(Icons.local_library_outlined, size: 54, color: scheme.primary),
                ),
                const SizedBox(height: 24),
                Text(
                  strings.t('app_name'),
                  style: TextStyle(
                    color: scheme.onPrimary,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  strings.t('app_tagline'),
                  style: TextStyle(color: scheme.onPrimary.withOpacity(0.8), fontSize: 13),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 32),
                SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(scheme.onPrimary),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
