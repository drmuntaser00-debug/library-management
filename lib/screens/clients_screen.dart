import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/loyalty_repository.dart';
import '../data/repositories/subscriber_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/saas_strings.dart';
import '../models/models.dart';
import '../services/analytics/fuzzy_search.dart';
import '../state/branch_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_filter_chips.dart';
import '../widgets/app_search_field.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/customer_quick_actions.dart';
import '../widgets/empty_state.dart';
import '../widgets/loading_state.dart';
import '../widgets/primary_button.dart';
import '../widgets/status_badge.dart';
import 'add_subscriber_screen.dart';

class ClientsScreen extends StatefulWidget {
  const ClientsScreen({super.key});

  @override
  State<ClientsScreen> createState() => _ClientsScreenState();
}

class _ClientsScreenState extends State<ClientsScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _loading = true;
  String _status = 'all';
  String _query = '';
  List<Subscriber> _subscribers = <Subscriber>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final repo = context.read<SubscriberRepository>();
      final branchId = context.read<BranchState>().currentBranchId;
      final list = await repo.list(status: _status, branchId: branchId);
      if (!mounted) return;
      setState(() {
        _subscribers = list;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Subscriber> get _filtered {
    if (_query.trim().isEmpty) return _subscribers;
    return filtetByFuzzy<Subscriber>(
      _subscribers,
      _query,
      (s) => '${s.name} ${s.phone ?? ''}',
      threshold: 45,
    );
  }

  Future<void> _showLoyaltyDialog(Subscriber subscriber) async {
    final strings = context.s;
    final colors = AppColors.of(context);
    final id = subscriber.id;
    if (id == null) return;
    final controller = TextEditingController();
    final notesController = TextEditingController();
    final history = await context.read<LoyaltyRepository>().history(id, limit: 5);
    if (!mounted) return;
    final applied = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          saasFormat(strings, 'loyalty_adjust_title', <String, Object>{'name': subscriber.name}),
        ),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  saasFormat(
                    strings,
                    'loyalty_current_balance',
                    <String, Object>{'points': subscriber.loyaltyPoints.toStringAsFixed(0)},
                  ),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: controller,
                  keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
                  decoration: InputDecoration(hintText: saasText(strings, 'loyalty_adjust_hint')),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: notesController,
                  decoration: InputDecoration(labelText: strings.t('notes')),
                ),
                if (history.isNotEmpty) ...<Widget>[
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    saasText(strings, 'loyalty_history_title'),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                  for (final tx in history)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          Text(
                            '${Formatters.dateTime(tx.createdAt)} • ${saasText(strings, 'loyalty_type_${tx.type}')}',
                            style: const TextStyle(fontSize: 11),
                          ),
                          Text(
                            tx.points >= 0
                                ? '+${tx.points.toStringAsFixed(0)}'
                                : tx.points.toStringAsFixed(0),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: tx.points >= 0 ? colors.success : colors.danger,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(strings.t('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(saasText(strings, 'loyalty_adjust_action')),
          ),
        ],
      ),
    );
    final delta = double.tryParse(controller.text.trim());
    controller.dispose();
    final notes = notesController.text.trim();
    notesController.dispose();
    if (applied != true || delta == null || delta == 0 || !mounted) return;
    try {
      await context.read<LoyaltyRepository>().adjustPoints(
            subscriberId: id,
            delta: delta,
            notes: notes.isEmpty ? null : notes,
          );
      if (!mounted) return;
      showAppSnackBar(context, saasText(strings, 'loyalty_adjust_done'), type: AppSnackType.success);
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _openEditor([Subscriber? subscriber]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AddSubscriberScreen(client: subscriber),
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _showRenewDialog(Subscriber subscriber) async {
    final strings = context.s;
    final daysController = TextEditingController(text: '30');
    final amountController = TextEditingController(
      text: (subscriber.subscriptionAmount > 0 ? subscriber.subscriptionAmount : 100)
          .toStringAsFixed(2),
    );
    final paidDebtController = TextEditingController(text: '0');
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.t('renew')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                controller: daysController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: strings.t('renew_days')),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: strings.t('renew_amount')),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: paidDebtController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: strings.t('renew_paid_debt')),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(strings.t('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(strings.t('confirm')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await context.read<SubscriberRepository>().renewSubscription(
            subscriberId: subscriber.id!,
            days: int.tryParse(daysController.text.trim()) ?? 30,
            amount: double.tryParse(amountController.text.trim()) ?? 0,
            paidDebt: double.tryParse(paidDebtController.text.trim()) ?? 0,
          );
      if (!mounted) return;
      showAppSnackBar(context, strings.t('renew_done'), type: AppSnackType.success);
      await _load();
    } catch (error) {
      if (mounted) {
        showAppSnackBar(context, '$error', type: AppSnackType.error);
      }
    }
  }

  Future<void> _showPayDebtDialog(Subscriber subscriber) async {
    final strings = context.s;
    final amountController = TextEditingController(text: subscriber.debts.toStringAsFixed(2));
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.t('pay_debt')),
        content: TextField(
          controller: amountController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: strings.t('pay_amount')),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(strings.t('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(strings.t('confirm')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await context.read<SubscriberRepository>().payDebt(
            subscriberId: subscriber.id!,
            amount: double.tryParse(amountController.text.trim()) ?? 0,
          );
      if (!mounted) return;
      showAppSnackBar(context, strings.t('pay_done'), type: AppSnackType.success);
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _showAddDebtDialog(Subscriber subscriber) async {
    final strings = context.s;
    final amountController = TextEditingController();
    final notesController = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.t('add_debt')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: strings.t('add_debt_amount')),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: notesController,
              decoration: InputDecoration(labelText: strings.t('notes')),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(strings.t('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(strings.t('confirm')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await context.read<SubscriberRepository>().addDebt(
            subscriberId: subscriber.id!,
            amount: double.tryParse(amountController.text.trim()) ?? 0,
            notes: notesController.text.trim().isEmpty ? null : notesController.text.trim(),
          );
      if (!mounted) return;
      showAppSnackBar(context, strings.t('add_debt_done'), type: AppSnackType.success);
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _clearDebt(Subscriber subscriber) async {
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
      if (!mounted) return;
      showAppSnackBar(context, strings.t('clear_debt_done'), type: AppSnackType.success);
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _delete(Subscriber subscriber) async {
    final strings = context.s;
    final confirmed = await showConfirmDialog(
      context,
      title: strings.t('delete'),
      message: strings.f('delete_subscriber_confirm', <String, Object>{'name': subscriber.name}),
      confirmLabel: strings.t('delete'),
      cancelLabel: strings.t('cancel'),
      danger: true,
    );
    if (!confirmed || !mounted) return;
    await context.read<SubscriberRepository>().softDelete(subscriber.id!);
    if (!mounted) return;
    showAppSnackBar(context, strings.t('subscriber_deleted'), type: AppSnackType.success);
    await _load();
  }

  Future<void> _showHistoryDialog(Subscriber subscriber) async {
    final strings = context.s;
    final repo = context.read<SubscriberRepository>();
    final payments = await repo.paymentsForSubscriber(subscriber.id!);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${strings.t('payments_history')} - ${subscriber.name}'),
        content: SizedBox(
          width: 380,
          child: payments.isEmpty
              ? Text(strings.t('history_empty'))
              : ListView(
                  shrinkWrap: true,
                  children: <Widget>[
                    for (final payment in payments)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(payment.typeLabel),
                        subtitle: Text(Formatters.dateTime(payment.paidAt)),
                        trailing: Text(Formatters.money(payment.amount)),
                      ),
                  ],
                ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(strings.t('close')),
          ),
        ],
      ),
    );
  }

  Color _statusColor(String status, AppColors colors) {
    switch (status) {
      case 'active':
        return colors.success;
      case 'expired':
        return colors.danger;
      default:
        return colors.warning;
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    return Column(
      children: <Widget>[
        Padding(
          padding: AppSpacing.pagePadding,
          child: Column(
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: AppSearchField(
                      controller: _searchController,
                      hint: strings.t('search_clients'),
                      onChanged: (value) => setState(() => _query = value),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  AppPrimaryButton(
                    label: strings.t('add_subscriber'),
                    icon: Icons.person_add_alt_1,
                    onPressed: () => _openEditor(),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              AppFilterChips(
                selectedId: _status,
                onSelected: (value) {
                  setState(() => _status = value);
                  _load();
                },
                options: <AppFilterOption>[
                  AppFilterOption(id: 'all', label: strings.t('all')),
                  AppFilterOption(id: 'active', label: strings.t('filter_active')),
                  AppFilterOption(id: 'expired', label: strings.t('filter_expired')),
                  AppFilterOption(id: 'pending', label: strings.t('filter_pending')),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? LoadingState(message: strings.t('loading'))
              : _filtered.isEmpty
                  ? EmptyState(
                      icon: Icons.people_alt_outlined,
                      title: strings.t('no_subscribers'),
                      message: _query.isEmpty ? strings.t('no_subscribers_desc') : strings.t('search_no_results'),
                      actionLabel: strings.t('add_subscriber'),
                      actionIcon: Icons.person_add_alt_1,
                      onAction: () => _openEditor(),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      itemCount: _filtered.length,
                      itemBuilder: (context, index) {
                        final subscriber = _filtered[index];
                        final days = subscriber.endDate == null
                            ? null
                            : subscriber.endDate!.difference(DateTime.now()).inDays;
                        return AppCard(
                          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                          padding: const EdgeInsets.all(AppSpacing.md),
                          onTap: () => _openEditor(subscriber),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(subscriber.name,
                                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                                    const SizedBox(height: 2),
                                    Text(
                                      <String>[
                                        if ((subscriber.phone ?? '').isNotEmpty) subscriber.phone!,
                                        if (subscriber.endDate != null) Formatters.date(subscriber.endDate),
                                        if (days != null) strings.f('days_left_value', <String, Object>{'days': days}),
                                      ].join(' • '),
                                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.muted),
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: <Widget>[
                                        StatusBadge(
                                          label: strings.t('status_${subscriber.status}'),
                                          color: _statusColor(subscriber.status, colors),
                                        ),
                                        if (subscriber.debts > 0) ...<Widget>[
                                          const SizedBox(width: 6),
                                          StatusBadge(
                                            label: Formatters.money(subscriber.debts),
                                            color: colors.danger,
                                          ),
                                        ],
                                        if (subscriber.loyaltyPoints > 0) ...<Widget>[
                                          const SizedBox(width: 6),
                                          StatusBadge(
                                            label: saasFormat(
                                              strings,
                                              'loyalty_points_short',
                                              <String, Object>{
                                                'points': subscriber.loyaltyPoints.toStringAsFixed(0),
                                              },
                                            ),
                                            color: colors.info,
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              CustomerQuickActions(
                                phone: subscriber.phone,
                                onError: () {
                                  showAppSnackBar(
                                    context,
                                    saasText(context.s, 'forbidden'),
                                    type: AppSnackType.warning,
                                  );
                                },
                              ),
                              PopupMenuButton<String>(
                                onSelected: (action) {
                                  switch (action) {
                                    case 'loyalty':
                                      _showLoyaltyDialog(subscriber);
                                      break;
                                    case 'renew':
                                      _showRenewDialog(subscriber);
                                      break;
                                    case 'pay':
                                      _showPayDebtDialog(subscriber);
                                      break;
                                    case 'addDebt':
                                      _showAddDebtDialog(subscriber);
                                      break;
                                    case 'clear':
                                      _clearDebt(subscriber);
                                      break;
                                    case 'history':
                                      _showHistoryDialog(subscriber);
                                      break;
                                    case 'edit':
                                      _openEditor(subscriber);
                                      break;
                                    case 'delete':
                                      _delete(subscriber);
                                      break;
                                  }
                                },
                                itemBuilder: (context) => <PopupMenuEntry<String>>[
                                  PopupMenuItem<String>(
                                    value: 'loyalty',
                                    child: Text(saasText(strings, 'nav_loyalty')),
                                  ),
                                  PopupMenuItem<String>(value: 'renew', child: Text(strings.t('renew'))),
                                  PopupMenuItem<String>(value: 'pay', child: Text(strings.t('pay_debt'))),
                                  PopupMenuItem<String>(value: 'addDebt', child: Text(strings.t('add_debt'))),
                                  PopupMenuItem<String>(value: 'clear', child: Text(strings.t('clear_debt'))),
                                  PopupMenuItem<String>(value: 'history', child: Text(strings.t('payments_history'))),
                                  PopupMenuItem<String>(value: 'edit', child: Text(strings.t('edit'))),
                                  PopupMenuItem<String>(value: 'delete', child: Text(strings.t('delete'))),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
