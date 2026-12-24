import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_strings.dart';
import '../../l10n/feature_strings.dart';
import '../../navigation/home_section.dart';
import '../../services/licensing/license_plans.dart';
import '../../state/license_controller.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_page.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/primary_button.dart';
import '../../widgets/section_header.dart';

/// شاشة الخطة الحالية وحدودها وتفعيل كود الترخيص.
class PlanLicenseScreen extends StatefulWidget {
  const PlanLicenseScreen({super.key});

  @override
  State<PlanLicenseScreen> createState() => _PlanLicenseScreenState();
}

class _PlanLicenseScreenState extends State<PlanLicenseScreen> {
  final TextEditingController _codeController = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _activate() async {
    final strings = context.s;
    final raw = _codeController.text.trim();
    if (raw.isEmpty) return;
    setState(() => _busy = true);
    try {
      final result = await context.read<LicenseController>().activate(raw);
      if (!mounted) return;
      if (result.valid) {
        final tier = result.tier ?? LicenseTier.basic;
        showAppSnackBar(
          context,
          featureFormat(strings, 'license_activated_ok', <String, Object>{
            'tier': featureText(strings, _tierKey(tier)),
          }),
          type: AppSnackType.success,
        );
        _codeController.clear();
      } else {
        final key = result.error == 'EXPIRED_CODE' ? 'license_expired_code' : 'license_invalid_code';
        showAppSnackBar(context, featureText(strings, key), type: AppSnackType.error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _tierKey(LicenseTier tier) {
    switch (tier) {
      case LicenseTier.basic:
        return 'license_tier_basic';
      case LicenseTier.pro:
        return 'license_tier_pro';
      case LicenseTier.enterprise:
        return 'license_tier_enterprise';
    }
  }

  String _limitText(AppStrings strings, int value) =>
      PlanLimits.isUnlimited(value) ? featureText(strings, 'license_unlimited') : '$value';

  String _statusText(AppStrings strings, LicenseState state) {
    if (state.activated) return featureText(strings, 'license_status_activated');
    if (state.isTrial) return featureText(strings, 'license_status_trial');
    return featureText(strings, 'license_status_basic');
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final state = context.watch<LicenseController>().state;
    final tierName = featureText(strings, _tierKey(state.tier));
    return AppPage(
      title: featureText(strings, 'license_title'),
      body: ListView(
        padding: AppSpacing.pagePadding,
        children: <Widget>[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(Icons.workspace_premium_outlined, color: colors.info),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        '${featureText(strings, 'license_current_plan')}: $tierName',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  '${featureText(strings, 'license_status')}: ${_statusText(strings, state)}',
                  style: TextStyle(color: colors.muted),
                ),
                if (state.isTrial && state.expiresAt != null) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    featureFormat(strings, 'license_trial_ends', <String, Object>{
                      'date': Formatters.date(state.expiresAt!),
                    }),
                    style: TextStyle(color: colors.muted),
                  ),
                  if (state.daysLeft != null)
                    Text(
                      featureFormat(strings, 'license_days_left', <String, Object>{'days': state.daysLeft!}),
                      style: TextStyle(color: colors.muted),
                    ),
                ],
                if (state.activated) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    state.expiresAt == null
                        ? featureText(strings, 'license_no_expiry')
                        : featureFormat(strings, 'license_trial_ends', <String, Object>{
                            'date': Formatters.date(state.expiresAt!),
                          }),
                    style: TextStyle(color: colors.muted),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                Text(featureText(strings, 'license_limits'), style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('${featureText(strings, 'license_max_users')}: ${_limitText(strings, state.plan.limits.maxUsers)}'),
                Text('${featureText(strings, 'license_max_branches')}: ${_limitText(strings, state.plan.limits.maxBranches)}'),
                Text('${featureText(strings, 'license_max_products')}: ${_limitText(strings, state.plan.limits.maxProducts)}'),
                const SizedBox(height: AppSpacing.md),
                Text(featureText(strings, 'license_features'), style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                for (final feature in LicenseFeature.values)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(
                      children: <Widget>[
                        Icon(
                          state.hasFeature(feature) ? Icons.check_circle : Icons.lock_outline,
                          size: 16,
                          color: state.hasFeature(feature) ? colors.success : colors.muted,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            featureText(strings, _featureKey(feature)),
                            style: TextStyle(
                              fontSize: 12.5,
                              color: state.hasFeature(feature) ? null : colors.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          SectionHeader(title: featureText(strings, 'license_activate_title'), icon: Icons.key_outlined),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                AppTextField(
                  controller: _codeController,
                  label: featureText(strings, 'license_code_hint'),
                  icon: Icons.vpn_key_outlined,
                ),
                const SizedBox(height: AppSpacing.md),
                AppPrimaryButton(
                  label: featureText(strings, 'license_activate'),
                  icon: Icons.verified_outlined,
                  loading: _busy,
                  expanded: true,
                  onPressed: _busy ? null : _activate,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          SectionHeader(title: featureText(strings, 'license_plan_features'), icon: Icons.layers_outlined),
          const SizedBox(height: AppSpacing.sm),
          for (final tier in LicenseTier.values)
            AppCard(
              margin: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          featureText(strings, _tierKey(tier)),
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                        ),
                      ),
                      if (tier == state.tier)
                        Icon(Icons.check_circle, color: colors.success, size: 18),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    featureText(strings, _tierDescKey(tier)),
                    style: TextStyle(color: colors.muted, fontSize: 12.5),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${featureText(strings, 'license_max_users')}: ${_limitText(strings, LicensePlans.forTier(tier).limits.maxUsers)}'
                    ' • ${featureText(strings, 'license_max_branches')}: ${_limitText(strings, LicensePlans.forTier(tier).limits.maxBranches)}'
                    ' • ${featureText(strings, 'license_max_products')}: ${_limitText(strings, LicensePlans.forTier(tier).limits.maxProducts)}',
                    style: TextStyle(color: colors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }

  static String _tierDescKey(LicenseTier tier) {
    switch (tier) {
      case LicenseTier.basic:
        return 'license_tier_basic_desc';
      case LicenseTier.pro:
        return 'license_tier_pro_desc';
      case LicenseTier.enterprise:
        return 'license_tier_enterprise_desc';
    }
  }

  static String _featureKey(LicenseFeature feature) {
    switch (feature) {
      case LicenseFeature.kitchen:
        return 'license_feat_kitchen';
      case LicenseFeature.purchases:
        return 'license_feat_purchases';
      case LicenseFeature.loyalty:
        return 'license_feat_loyalty';
      case LicenseFeature.audit:
        return 'license_feat_audit';
      case LicenseFeature.accounting:
        return 'license_feat_accounting';
      case LicenseFeature.publicBackup:
        return 'license_feat_public_backup';
      case LicenseFeature.hub:
        return 'license_feat_hub';
      case LicenseFeature.reports:
        return 'license_feat_reports';
      case LicenseFeature.multiBranch:
        return 'license_feat_multi_branch';
    }
  }
}

/// شاشة قفل تظهر عند فتح قسم يحتاج باقة أعلى.
class LicenseLockedView extends StatelessWidget {
  const LicenseLockedView({super.key, required this.section, this.title});

  final HomeSection section;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final needed = section == HomeSection.branches ? LicenseTier.enterprise : LicenseTier.pro;
    final neededName = featureText(
      strings,
      needed == LicenseTier.enterprise ? 'license_tier_enterprise' : 'license_tier_pro',
    );
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.lock_outline, size: 56, color: colors.warning),
              const SizedBox(height: AppSpacing.md),
              Text(
                featureText(strings, 'license_locked_title'),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                featureFormat(strings, 'license_locked_body', <String, Object>{
                  'section': title ?? section.name,
                  'tier': neededName,
                }),
                style: TextStyle(color: colors.muted),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.lg),
              AppPrimaryButton(
                label: featureText(strings, 'license_view_plans'),
                icon: Icons.workspace_premium_outlined,
                expanded: true,
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const PlanLicenseScreen()),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ربط قسم في الواجهة بميزة تحتاج باقة معيّنة (أو null لو القسم أساسي).
LicenseFeature? licenseFeatureForSection(HomeSection section) {
  switch (section) {
    case HomeSection.kitchen:
      return LicenseFeature.kitchen;
    case HomeSection.purchases:
      return LicenseFeature.purchases;
    case HomeSection.loyalty:
      return LicenseFeature.loyalty;
    case HomeSection.audit:
      return LicenseFeature.audit;
    case HomeSection.branches:
      return LicenseFeature.multiBranch;
    default:
      return null;
  }
}
