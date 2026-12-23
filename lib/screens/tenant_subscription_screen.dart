import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/auth_repository.dart';
import '../data/repositories/branch_repository.dart';
import '../data/repositories/product_repository.dart';
import '../data/repositories/subscriber_repository.dart';
import '../data/repositories/tenant_subscription_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/saas_strings.dart';
import '../models/tenant_subscription.dart';
import '../services/licensing/subscription_policy.dart';
import '../services/security/access_guard.dart';
import '../services/security/permissions.dart';
import '../state/auth_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/loading_state.dart';
import '../widgets/primary_button.dart';
import '../widgets/secondary_button.dart';
import '../widgets/section_header.dart';
import '../widgets/status_badge.dart';

/// شاشة اشتراك النشاط في المنصة: الباقة الحالية، حدود الاستخدام، وتفعيل الباقات.
class TenantSubscriptionScreen extends StatefulWidget {
  const TenantSubscriptionScreen({super.key});

  @override
  State<TenantSubscriptionScreen> createState() => _TenantSubscriptionScreenState();
}

class _TenantSubscriptionScreenState extends State<TenantSubscriptionScreen> {
  bool _loading = true;
  bool _busy = false;
  TenantSubscription? _subscription;
  int _usersCount = 0;
  int _branchesCount = 0;
  int _productsCount = 0;
  int _subscribersCount = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final sub = await context.read<TenantSubscriptionRepository>().current();
      final users = (await context.read<AuthRepository>().listUsers()).length;
      final branches = await context.read<BranchRepository>().count();
      final stats = await context.read<ProductRepository>().inventoryStats();
      final products = (stats['totalProducts'] as int?) ?? 0;
      final subscribers = await context.read<SubscriberRepository>().count();
      if (!mounted) return;
      setState(() {
        _subscription = sub;
        _usersCount = users;
        _branchesCount = branches;
        _productsCount = products;
        _subscribersCount = subscribers;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _activate(TenantPlanOption plan, {int? durationDays}) async {
    final strings = context.s;
    try {
      requirePermission(context.read<AuthState>().currentUser, AppPermission.manageSubscription);
    } catch (error) {
      showAppSnackBar(context, '$error', type: AppSnackType.error);
      return;
    }
    final ok = await showConfirmDialog(
      context,
      title: saasText(strings, 'subscription_title'),
      message: saasFormat(
        strings,
        'subscription_activate_confirm',
        <String, Object>{'plan': plan.name(Localizations.localeOf(context).languageCode)},
      ),
      confirmLabel: saasText(strings, 'subscription_activate'),
      cancelLabel: strings.t('cancel'),
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<TenantSubscriptionRepository>().activate(
            plan: plan,
            durationDays: durationDays,
          );
      if (!mounted) return;
      showAppSnackBar(context, saasText(strings, 'subscription_activated'), type: AppSnackType.success);
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelCurrent() async {
    final strings = context.s;
    final sub = _subscription;
    if (sub?.id == null) return;
    final ok = await showConfirmDialog(
      context,
      title: saasText(strings, 'subscription_title'),
      message: saasText(strings, 'subscription_cancel_confirm'),
      confirmLabel: saasText(strings, 'subscription_cancel'),
      cancelLabel: strings.t('cancel'),
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<TenantSubscriptionRepository>().cancel(sub!.id!);
      if (!mounted) return;
      showAppSnackBar(context, saasText(strings, 'subscription_cancelled'), type: AppSnackType.success);
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _healthLabel(AppStrings strings, SubscriptionHealth health) {
    switch (health) {
      case SubscriptionHealth.lifetime:
        return saasText(strings, 'subscription_status_lifetime');
      case SubscriptionHealth.active:
        return saasText(strings, 'subscription_status_active');
      case SubscriptionHealth.expiringSoon:
        return saasText(strings, 'subscription_status_expiring');
      case SubscriptionHealth.grace:
        return saasText(strings, 'subscription_status_grace');
      case SubscriptionHealth.expired:
        return saasText(strings, 'subscription_status_expired');
      case SubscriptionHealth.cancelled:
        return saasText(strings, 'subscription_status_cancelled');
    }
  }

  Color _healthColor(SubscriptionHealth health, AppColors colors) {
    switch (health) {
      case SubscriptionHealth.lifetime:
      case SubscriptionHealth.active:
        return colors.success;
      case SubscriptionHealth.expiringSoon:
        return colors.warning;
      case SubscriptionHealth.grace:
      case SubscriptionHealth.expired:
        return colors.danger;
      case SubscriptionHealth.cancelled:
        return colors.muted;
    }
  }

  Widget _usageRow(
    AppStrings strings,
    AppColors colors,
    String labelKey,
    int used,
    int max,
  ) {
    final unlimited = max < 0;
    final over = !unlimited && !withinLimit(used, max);
    final value = unlimited
        ? '$used / ${saasText(strings, 'subscription_unlimited')}'
        : '$used / $max';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Text(saasText(strings, labelKey)),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: over ? colors.danger : colors.muted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusCard(AppStrings strings, AppColors colors) {
    final code = Localizations.localeOf(context).languageCode;
    final sub = _subscription;
    final status = evaluateSubscription(sub, DateTime.now());
    final planName = sub == null
        ? '-'
        : (TenantPlanOption.byCode(sub.planCode)?.name(code) ?? sub.planName);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  saasText(strings, 'subscription_current'),
                  style: TextStyle(color: colors.muted, fontSize: 12),
                ),
              ),
              StatusBadge(
                label: _healthLabel(strings, status.health),
                color: _healthColor(status.health, colors),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(planName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
          const SizedBox(height: AppSpacing.sm),
          if (sub != null) ...<Widget>[
            Text(
              '${saasText(strings, 'subscription_starts')}: ${Formatters.date(sub.startsAt)}',
              style: TextStyle(color: colors.muted, fontSize: 12),
            ),
            Text(
              sub.expiresAt == null
                  ? saasText(strings, 'subscription_never_expires')
                  : '${saasText(strings, 'subscription_expires')}: ${Formatters.date(sub.expiresAt)}'
                      ' (${saasFormat(strings, 'subscription_days_left', <String, Object>{'days': status.daysLeft ?? 0})})',
              style: TextStyle(color: colors.muted, fontSize: 12),
            ),
            const Divider(height: AppSpacing.xl),
            Text(
              saasText(strings, 'subscription_usage'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: AppSpacing.xs),
            _usageRow(strings, colors, 'subscription_users', _usersCount, sub.maxUsers),
            _usageRow(strings, colors, 'subscription_branches', _branchesCount, sub.maxBranches),
            _usageRow(strings, colors, 'subscription_products', _productsCount, sub.maxProducts),
            _usageRow(strings, colors, 'subscription_subscribers', _subscribersCount, sub.maxSubscribers),
          ],
          if (sub != null && !sub.isLifetime) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            AppSecondaryButton(
              label: saasText(strings, 'subscription_cancel'),
              icon: Icons.cancel_outlined,
              expanded: true,
              onPressed: _busy ? null : _cancelCurrent,
            ),
          ],
        ],
      ),
    );
  }

  Widget _planCard(AppStrings strings, AppColors colors, TenantPlanOption plan) {
    final code = Localizations.localeOf(context).languageCode;
    final limits = <String>[
      '${saasText(strings, 'subscription_users')}: '
          '${plan.maxUsers < 0 ? saasText(strings, 'subscription_unlimited') : plan.maxUsers}',
      '${saasText(strings, 'subscription_branches')}: '
          '${plan.maxBranches < 0 ? saasText(strings, 'subscription_unlimited') : plan.maxBranches}',
    ];
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  plan.name(code),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
              if (!plan.isLifetime)
                Text(
                  '${Formatters.money(plan.monthlyPrice)} / ${saasText(strings, 'subscription_month')}',
                  style: TextStyle(color: colors.info, fontWeight: FontWeight.w700, fontSize: 12),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(plan.description(code), style: TextStyle(color: colors.muted, fontSize: 12.5)),
          const SizedBox(height: AppSpacing.xs),
          Text(limits.join(' • '), style: TextStyle(color: colors.muted, fontSize: 12)),
          const SizedBox(height: AppSpacing.md),
          if (plan.isLifetime)
            AppSecondaryButton(
              label: saasText(strings, 'subscription_free_local'),
              icon: Icons.home_outlined,
              expanded: true,
              onPressed: _busy ? null : () => _activate(plan),
            )
          else ...<Widget>[
            AppPrimaryButton(
              label: '${saasText(strings, 'subscription_activate')} (${Formatters.money(plan.yearlyPrice)} / ${saasText(strings, 'subscription_year')})',
              icon: Icons.workspace_premium_outlined,
              expanded: true,
              onPressed: _busy ? null : () => _activate(plan),
            ),
            const SizedBox(height: AppSpacing.sm),
            AppSecondaryButton(
              label: saasText(strings, 'subscription_activate_monthly'),
              icon: Icons.calendar_month_outlined,
              expanded: true,
              onPressed: _busy ? null : () => _activate(plan, durationDays: 30),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    if (_loading) return LoadingState(message: strings.t('loading'));
    return ListView(
      padding: AppSpacing.pagePadding,
      children: <Widget>[
        _statusCard(strings, colors),
        const SizedBox(height: AppSpacing.xl),
        SectionHeader(
          title: saasText(strings, 'subscription_plans_title'),
          icon: Icons.workspace_premium_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final plan in TenantPlanOption.catalog) _planCard(strings, colors, plan),
        _planCard(strings, colors, TenantPlanOption.local),
        const SizedBox(height: AppSpacing.xxl),
      ],
    );
  }
}
