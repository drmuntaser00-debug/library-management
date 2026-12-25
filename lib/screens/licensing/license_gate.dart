import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_strings.dart';
import '../../l10n/license_strings.dart';
import '../../state/license_controller.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_card.dart';
import '../../widgets/secondary_button.dart';
import '../hub_login_screen.dart';
import 'license_activation_card.dart';

/// بيقفل التطبيق كله (كل الشاشات) لو الاشتراك مش شغال، حتى من غير إنترنت.
/// بيتحط في builder بتاع MaterialApp، فمفيش شاشة تقدر تتفتح من وراه.
class LicenseGate extends StatelessWidget {
  const LicenseGate({super.key, required this.child, this.allowServerLogin = true});

  final Widget child;

  /// تطبيق SaaS: جهاز الموظف يقدر يتصل بسيرفر المحل ويشتغل باشتراكه.
  final bool allowServerLogin;

  @override
  Widget build(BuildContext context) {
    final license = context.watch<LicenseController>();
    if (!license.loaded || !license.isLocked) {
      if (license.access == LicenseAccess.unconfigured) {
        return Banner(
          message: 'DEV',
          location: BannerLocation.topEnd,
          child: child,
        );
      }
      return child;
    }
    // Navigator خاص بشاشة القفل: بيدّي TextField والـ dialogs اللي محتاجاها.
    return Navigator(
      key: ValueKey<LicenseAccess>(license.access),
      onGenerateRoute: (_) => MaterialPageRoute<void>(
        builder: (_) => LicenseLockScreen(allowServerLogin: allowServerLogin),
      ),
    );
  }
}

class LicenseLockScreen extends StatelessWidget {
  const LicenseLockScreen({super.key, this.allowServerLogin = true});

  final bool allowServerLogin;

  String _message(AppStrings strings, LicenseController license) {
    final date = Formatters.date(license.state.expiresAt);
    switch (license.access) {
      case LicenseAccess.expired:
        return licText(
          strings,
          license.state.isTrial ? 'lic_locked_trial_expired' : 'lic_locked_expired',
          <String, Object>{'date': date},
        );
      case LicenseAccess.clockTampered:
        return licText(strings, 'lic_locked_clock');
      case LicenseAccess.appModified:
        return licText(strings, 'lic_locked_modified');
      default:
        return licText(strings, 'lic_locked_needs');
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final license = context.watch<LicenseController>();
    final device = license.deviceId;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: AppSpacing.pagePadding,
              shrinkWrap: true,
              children: <Widget>[
                Icon(
                  license.access == LicenseAccess.clockTampered ? Icons.schedule_outlined : Icons.lock_outline,
                  size: 56,
                  color: colors.danger,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  licText(strings, 'lic_locked_title'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(_message(strings, license), textAlign: TextAlign.center, style: TextStyle(color: colors.muted)),
                const SizedBox(height: AppSpacing.lg),
                if (license.access != LicenseAccess.clockTampered && license.access != LicenseAccess.appModified)
                  LicenseActivationCard(showTrial: license.access == LicenseAccess.needsActivation),
                const SizedBox(height: AppSpacing.sm),
                AppSecondaryButton(
                  label: licText(strings, 'lic_check_now'),
                  icon: Icons.refresh,
                  expanded: true,
                  onPressed: license.busy ? null : () => license.refreshOnline(),
                ),
                if (allowServerLogin) ...<Widget>[
                  const SizedBox(height: AppSpacing.md),
                  AppCard(
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.dns_outlined),
                      title: Text(licText(strings, 'lic_connect_server')),
                      subtitle: Text(licText(strings, 'lic_connect_server_sub')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const HubLoginScreen()),
                      ),
                    ),
                  ),
                ],
                if (device != null) ...<Widget>[
                  const SizedBox(height: AppSpacing.md),
                  SelectableText(
                    licText(strings, 'lic_device', <String, Object>{'id': device.substring(0, 12).toUpperCase()}),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.muted, fontSize: 12),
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
