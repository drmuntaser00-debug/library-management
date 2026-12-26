import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/auth_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/feature_strings.dart';
import '../l10n/saas_strings.dart';
import '../services/backup/backup_service.dart';
import '../services/backup/public_backup_service.dart';
import '../services/notifications/notification_navigation.dart';
import '../services/security/app_lock_service.dart';
import '../services/sync/hub_deep_link_service.dart';
import '../domain/verticals/activity_layout.dart';
import '../state/app_settings_state.dart';
import '../state/auth_state.dart';
import '../utils/formatters.dart';
import '../widgets/app_snackbar.dart';
import 'extras/app_lock_screen.dart';
import 'home_shell.dart';
import 'hub_join_router.dart';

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
    await _maybeOfferPublicRestore();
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      HubDeepLinkService.instance.markUiReady();
      final pending = HubDeepLinkService.instance.takePending();
      if (pending == null) return;
      final navContext = appNavigatorKey.currentContext;
      if (navContext != null) openHubJoinTarget(navContext, pending);
    });
  }

  /// أول تشغيل بعد إعادة التثبيت: لو مفيش مستخدمين وفي نسخة احتياطية
  /// في مجلد التنزيلات نعرض استعادتها.
  Future<void> _maybeOfferPublicRestore() async {
    try {
      final authRepository = context.read<AuthRepository>();
      if (await authRepository.countUsers() > 0) return;
      final publicService = context.read<PublicBackupService>();
      final latest = await publicService.latest();
      if (latest == null || !mounted) return;
      final strings = context.s;
      final accepted = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: Text(featureText(strings, 'backup_restore_found_title')),
          content: Text(
            featureFormat(strings, 'backup_restore_found_body', <String, Object>{
              'date': Formatters.dateTime(latest.modifiedAt),
            }),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(featureText(strings, 'backup_restore_later')),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(featureText(strings, 'backup_restore_accept')),
            ),
          ],
        ),
      );
      if (accepted != true || !mounted) return;
      String content;
      try {
        content = await publicService.read(latest);
      } on FormatException {
        if (!mounted) return;
        final pin = await _askRestorePin();
        if (pin == null) return;
        try {
          content = await publicService.read(latest, pin: pin);
        } catch (_) {
          if (mounted) {
            showAppSnackBar(context, featureText(context.s, 'backup_public_pin_wrong'), type: AppSnackType.error);
          }
          return;
        }
      }
      await context.read<BackupService>().importFromJson(content);
      if (mounted) {
        showAppSnackBar(context, saasText(context.s, 'backup_restored'), type: AppSnackType.success);
      }
    } catch (_) {
      // لا نمنع فتح التطبيق لو الاستعادة فشلت.
    }
  }

  Future<String?> _askRestorePin() async {
    final strings = context.s;
    final controller = TextEditingController();
    final pin = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(featureText(strings, 'backup_public_pin_required')),
        content: TextField(
          controller: controller,
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: featureText(strings, 'backup_public_pin_label')),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(strings.t('cancel'))),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: Text(strings.t('ok')),
          ),
        ],
      ),
    );
    return (pin == null || pin.isEmpty) ? null : pin;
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
                  strings.t(activityAppTitleKey(context.watch<AppSettingsState>().business.id)),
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
