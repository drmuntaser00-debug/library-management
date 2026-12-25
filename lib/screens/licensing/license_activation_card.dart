import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_strings.dart';
import '../../l10n/feature_strings.dart';
import '../../l10n/license_strings.dart';
import '../../services/licensing/license_plans.dart';
import '../../state/license_controller.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/primary_button.dart';
import '../../widgets/secondary_button.dart';

String licenseTierName(AppStrings strings, LicenseTier tier) {
  switch (tier) {
    case LicenseTier.basic:
      return featureText(strings, 'license_tier_basic');
    case LicenseTier.pro:
      return featureText(strings, 'license_tier_pro');
    case LicenseTier.enterprise:
      return featureText(strings, 'license_tier_enterprise');
  }
}

/// إدخال كود التفعيل (وبدء التجربة لو لسه ما بدأتش). الرسائل بتظهر جوه البطاقة
/// نفسها عشان تشتغل كمان في شاشة القفل اللي مالهاش Scaffold عادي.
class LicenseActivationCard extends StatefulWidget {
  const LicenseActivationCard({super.key, this.showTrial = false});

  final bool showTrial;

  @override
  State<LicenseActivationCard> createState() => _LicenseActivationCardState();
}

class _LicenseActivationCardState extends State<LicenseActivationCard> {
  final TextEditingController _code = TextEditingController();
  String? _message;
  bool _ok = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _activate() async {
    final raw = _code.text.trim();
    if (raw.isEmpty) return;
    final controller = context.read<LicenseController>();
    final strings = context.s;
    final error = await controller.activate(raw);
    if (!mounted) return;
    setState(() {
      _ok = error == null;
      final token = controller.token;
      _message = error == null && token != null
          ? licText(strings, 'lic_activated_ok', <String, Object>{
              'plan': licPlanName(strings, token.plan),
              'tier': licenseTierName(strings, token.tier),
            })
          : licError(strings, error ?? 'SERVER_ERROR');
      if (_ok) _code.clear();
    });
  }

  Future<void> _trial() async {
    final controller = context.read<LicenseController>();
    final strings = context.s;
    final error = await controller.startTrial();
    if (!mounted) return;
    setState(() {
      _ok = error == null;
      _message = error == null
          ? licText(strings, 'lic_trial_ok', <String, Object>{
              'date': Formatters.date(controller.state.expiresAt),
            })
          : licError(strings, error);
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final controller = context.watch<LicenseController>();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AppTextField(
            controller: _code,
            label: licText(strings, 'lic_code_label'),
            hint: licText(strings, 'lic_code_hint'),
            icon: Icons.vpn_key_outlined,
            onSubmitted: (_) => _activate(),
          ),
          const SizedBox(height: AppSpacing.md),
          AppPrimaryButton(
            label: licText(strings, 'lic_activate'),
            icon: Icons.verified_outlined,
            loading: controller.busy,
            expanded: true,
            onPressed: controller.busy ? null : _activate,
          ),
          if (widget.showTrial) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            AppSecondaryButton(
              label: licText(strings, 'lic_start_trial'),
              icon: Icons.hourglass_top_outlined,
              expanded: true,
              onPressed: controller.busy ? null : _trial,
            ),
          ],
          if (_message != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(
              _message!,
              style: TextStyle(color: _ok ? colors.success : colors.danger, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Text(licText(strings, 'lic_needs_internet'), style: TextStyle(color: colors.muted, fontSize: 12)),
        ],
      ),
    );
  }
}
