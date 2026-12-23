import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/loyalty_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/saas_strings.dart';
import '../models/models.dart';
import '../services/loyalty/loyalty_rules.dart';
import '../services/security/permissions.dart';
import '../state/auth_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/app_text_field.dart';
import '../widgets/empty_state.dart';
import '../widgets/loading_state.dart';
import '../widgets/primary_button.dart';
import '../widgets/section_header.dart';

/// إدارة برنامج ولاء العملاء: الإعدادات وأعلى العملاء وتعديل النقاط.
class LoyaltyScreen extends StatefulWidget {
  const LoyaltyScreen({super.key});

  @override
  State<LoyaltyScreen> createState() => _LoyaltyScreenState();
}

class _LoyaltyScreenState extends State<LoyaltyScreen> {
  bool _loading = true;
  bool _saving = false;
  bool _enabled = true;
  LoyaltyRules _rules = LoyaltyRules.defaults;
  List<Subscriber> _topCustomers = <Subscriber>[];
  final TextEditingController _earnRate = TextEditingController();
  final TextEditingController _pointValue = TextEditingController();
  final TextEditingController _maxRedeem = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _earnRate.dispose();
    _pointValue.dispose();
    _maxRedeem.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final settings = await context.read<SettingsRepository>().getAll();
      final rules = LoyaltyRules.fromSettings(settings);
      final customers = await context.read<LoyaltyRepository>().topCustomers(limit: 20);
      if (!mounted) return;
      _earnRate.text = rules.earnRate.toString();
      _pointValue.text = rules.pointValue.toString();
      _maxRedeem.text = rules.maxRedeemPercent.toStringAsFixed(0);
      setState(() {
        _rules = rules;
        _enabled = rules.enabled;
        _topCustomers = customers;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveSettings() async {
    final strings = context.s;
    if (!can(context.read<AuthState>().currentUser, AppPermission.manageSettings)) {
      showAppSnackBar(context, saasText(strings, 'forbidden'), type: AppSnackType.error);
      return;
    }
    setState(() => _saving = true);
    try {
      await context.read<SettingsRepository>().setValues(<String, String>{
        'loyalty_enabled': _enabled ? '1' : '0',
        'loyalty_earn_rate': _earnRate.text.trim().isEmpty ? '0.05' : _earnRate.text.trim(),
        'loyalty_point_value': _pointValue.text.trim().isEmpty ? '1.0' : _pointValue.text.trim(),
        'loyalty_max_redeem_percent':
            _maxRedeem.text.trim().isEmpty ? '50' : _maxRedeem.text.trim(),
      });
      if (!mounted) return;
      showAppSnackBar(context, saasText(strings, 'loyalty_saved'), type: AppSnackType.success);
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _adjustPoints(Subscriber subscriber) async {
    final strings = context.s;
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
          width: 380,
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
                              color: tx.points >= 0
                                  ? AppColors.of(dialogContext).success
                                  : AppColors.of(dialogContext).danger,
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

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final isAdmin = can(context.watch<AuthState>().currentUser, AppPermission.manageSettings);
    if (_loading) return LoadingState(message: strings.t('loading'));
    return ListView(
      padding: AppSpacing.pagePadding,
      children: <Widget>[
        if (isAdmin) ...<Widget>[
          SectionHeader(
            title: saasText(strings, 'loyalty_settings_title'),
            icon: Icons.card_giftcard_outlined,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _enabled,
                  onChanged: (value) => setState(() => _enabled = value),
                  title: Text(saasText(strings, 'loyalty_enabled')),
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextField(
                  controller: _earnRate,
                  label: saasText(strings, 'loyalty_earn_rate'),
                  icon: Icons.trending_up,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  controller: _pointValue,
                  label: saasText(strings, 'loyalty_point_value'),
                  icon: Icons.currency_exchange,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  controller: _maxRedeem,
                  label: saasText(strings, 'loyalty_max_redeem'),
                  icon: Icons.percent,
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: AppSpacing.md),
                AppPrimaryButton(
                  label: strings.t('save'),
                  icon: Icons.save_outlined,
                  loading: _saving,
                  expanded: true,
                  onPressed: _saveSettings,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
        ],
        SectionHeader(
          title: saasText(strings, 'loyalty_top_customers'),
          icon: Icons.emoji_events_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (_topCustomers.isEmpty)
          EmptyState(
            icon: Icons.card_giftcard_outlined,
            title: saasText(strings, 'loyalty_no_customers'),
          )
        else
          AppCard(
            child: Column(
              children: <Widget>[
                for (final customer in _topCustomers)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: colors.infoSurface,
                      child: Text(
                        customer.name.isEmpty ? '?' : customer.name.substring(0, 1),
                        style: TextStyle(color: colors.info, fontWeight: FontWeight.w700),
                      ),
                    ),
                    title: Text(customer.name),
                    subtitle: Text(
                      saasFormat(
                        strings,
                        'loyalty_points_short',
                        <String, Object>{'points': customer.loyaltyPoints.toStringAsFixed(0)},
                      ),
                      style: TextStyle(color: colors.muted, fontSize: 12),
                    ),
                    trailing: Text(
                      Formatters.money(_rules.pointsValue(customer.loyaltyPoints)),
                      style: TextStyle(color: colors.info, fontWeight: FontWeight.w700),
                    ),
                    onTap: () => _adjustPoints(customer),
                  ),
              ],
            ),
          ),
        const SizedBox(height: AppSpacing.xxl),
      ],
    );
  }
}
