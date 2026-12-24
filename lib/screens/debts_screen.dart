import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/subscriber_repository.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/analytics/debt_risk.dart';
import '../state/app_events.dart';
import '../state/branch_state.dart';
import '../state/live_refresh.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/loading_state.dart';
import '../widgets/section_header.dart';
import '../widgets/stat_card.dart';
import '../widgets/status_badge.dart';

class DebtsScreen extends StatefulWidget {
  const DebtsScreen({super.key});

  @override
  State<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends State<DebtsScreen> with LiveRefresh<DebtsScreen> {
  bool _loading = true;
  List<DebtRisk> _debtors = <DebtRisk>[];

  @override
  void initState() {
    super.initState();
    startLiveRefresh();
    _load();
  }

  @override
  void dispose() {
    stopLiveRefresh();
    super.dispose();
  }

  @override
  void onLiveDataChanged() => _load(silent: true);

  Future<void> _load({bool silent = false}) async {
    if (!mounted) return;
    if (!silent) setState(() => _loading = true);
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final subscribers = await context.read<SubscriberRepository>().list(branchId: branchId);
      final ranked = rankDebtRisk(subscribers);
      if (!mounted) return;
      setState(() {
        _debtors = ranked;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  double get _totalDebt => _debtors.fold<double>(0, (sum, d) => sum + d.subscriber.debts);

  Future<void> _pay(Subscriber subscriber) async {
    final strings = context.s;
    final controller = TextEditingController(text: subscriber.debts.toStringAsFixed(2));
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.t('pay_debt')),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: strings.t('pay_amount')),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(strings.t('cancel'))),
          ElevatedButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(strings.t('confirm'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<SubscriberRepository>().payDebt(
            subscriberId: subscriber.id!,
            amount: double.tryParse(controller.text.trim()) ?? 0,
          );
      AppEvents.instance.notifyDataChanged('debts');
      if (!mounted) return;
      showAppSnackBar(context, strings.t('pay_done'), type: AppSnackType.success);
      await _load(silent: true);
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _clear(Subscriber subscriber) async {
    final strings = context.s;
    final confirmed = await showConfirmDialog(
      context,
      title: strings.t('clear_debt'),
      message: strings.f('clear_debt_confirm', <String, Object>{
        'name': subscriber.name,
        'amount': Formatters.money(subscriber.debts),
      }),
      confirmLabel: strings.t('confirm'),
      cancelLabel: strings.t('cancel'),
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await context.read<SubscriberRepository>().clearDebt(subscriberId: subscriber.id!);
      AppEvents.instance.notifyDataChanged('debts');
      if (!mounted) return;
      showAppSnackBar(context, strings.t('clear_debt_done'), type: AppSnackType.success);
      await _load(silent: true);
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    if (_loading) return LoadingState(message: strings.t('loading'));
    if (_debtors.isEmpty) {
      return EmptyState(
        icon: Icons.account_balance_wallet_outlined,
        title: strings.t('no_debts'),
        message: strings.t('no_debts_desc'),
      );
    }
    final average = _debtors.isEmpty ? 0.0 : _totalDebt / _debtors.length;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: AppSpacing.pagePadding,
        children: <Widget>[
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.md,
            children: <Widget>[
              SizedBox(
                width: 200,
                height: 112,
                child: StatCard(
                  title: strings.t('debts_total'),
                  value: Formatters.money(_totalDebt),
                  icon: Icons.account_balance_wallet_outlined,
                  color: colors.danger,
                ),
              ),
              SizedBox(
                width: 200,
                height: 112,
                child: StatCard(
                  title: strings.t('debts_debtors'),
                  value: '${_debtors.length}',
                  icon: Icons.people_outline,
                  color: colors.warning,
                ),
              ),
              SizedBox(
                width: 200,
                height: 112,
                child: StatCard(
                  title: strings.t('debts_average'),
                  value: Formatters.money(average),
                  icon: Icons.calculate_outlined,
                  color: colors.info,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          SectionHeader(title: strings.t('debts_desc'), icon: Icons.sort),
          const SizedBox(height: AppSpacing.sm),
          for (final item in _debtors)
            AppCard(
              margin: const EdgeInsets.only(bottom: AppSpacing.sm),
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          item.subscriber.name,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          <String>[
                            if ((item.subscriber.phone ?? '').isNotEmpty) item.subscriber.phone!,
                            Formatters.money(item.subscriber.debts),
                            '${item.overdueDays}d',
                          ].join(' • '),
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.muted),
                        ),
                        const SizedBox(height: 6),
                        StatusBadge(
                          label: item.score >= 70
                              ? strings.t('risk_high')
                              : (item.score >= 40 ? strings.t('risk_medium') : strings.t('risk_low')),
                          color: item.score >= 70
                              ? colors.danger
                              : (item.score >= 40 ? colors.warning : colors.success),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: strings.t('pay_debt'),
                    icon: const Icon(Icons.payments_outlined),
                    onPressed: () => _pay(item.subscriber),
                  ),
                  IconButton(
                    tooltip: strings.t('clear_debt'),
                    icon: const Icon(Icons.done_all),
                    onPressed: () => _clear(item.subscriber),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
