import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/subscription_plan_repository.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/app_text_field.dart';
import '../widgets/empty_state.dart';
import '../widgets/info_row.dart';
import '../widgets/loading_state.dart';
import '../widgets/primary_button.dart';
import '../widgets/status_badge.dart';

class SubscriptionPlansScreen extends StatefulWidget {
  const SubscriptionPlansScreen({super.key});

  @override
  State<SubscriptionPlansScreen> createState() => _SubscriptionPlansScreenState();
}

class _SubscriptionPlansScreenState extends State<SubscriptionPlansScreen> {
  bool _loading = true;
  List<SubscriptionPlan> _plans = <SubscriptionPlan>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final plans = await context.read<SubscriptionPlanRepository>().list();
      if (!mounted) return;
      setState(() {
        _plans = plans;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openEditor({SubscriptionPlan? plan}) async {
    final strings = context.s;
    final codeController = TextEditingController(text: plan?.code ?? '');
    final nameController = TextEditingController(text: plan?.name ?? '');
    final nameArController = TextEditingController(text: plan?.nameAr ?? '');
    final priceController = TextEditingController(text: (plan?.price ?? 0).toStringAsFixed(2));
    final daysController = TextEditingController(text: '${plan?.durationDays ?? 30}');
    final maxUsersController = TextEditingController(text: '${plan?.maxUsers ?? 3}');
    final maxSubsController = TextEditingController(text: '${plan?.maxSubscribers ?? 100}');
    final maxProductsController = TextEditingController(text: '${plan?.maxProducts ?? 500}');
    final featuresController = TextEditingController(text: (plan?.features ?? const <String>[]).join('\n'));
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.t(plan == null ? 'add_plan' : 'edit_plan')),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (plan == null) ...<Widget>[
                    AppTextField(
                      controller: codeController,
                      label: strings.t('plan_code'),
                      icon: Icons.qr_code_2,
                      validator: (v) => (v == null || v.trim().isEmpty) ? strings.t('required_field') : null,
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  AppTextField(
                    controller: nameArController,
                    label: strings.t('plan_name_ar'),
                    icon: Icons.translate,
                    validator: (v) => (v == null || v.trim().isEmpty) ? strings.t('required_field') : null,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(controller: nameController, label: strings.t('plan_name_en'), icon: Icons.language),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: <Widget>[
                      Expanded(child: AppTextField(controller: priceController, label: strings.t('plan_price'), icon: Icons.payments_outlined, keyboardType: const TextInputType.numberWithOptions(decimal: true))),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(child: AppTextField(controller: daysController, label: strings.t('plan_duration_days'), icon: Icons.timer_outlined, keyboardType: TextInputType.number)),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: <Widget>[
                      Expanded(child: AppTextField(controller: maxUsersController, label: strings.t('plan_max_users'), keyboardType: TextInputType.number)),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(child: AppTextField(controller: maxSubsController, label: strings.t('plan_max_subscribers'), keyboardType: TextInputType.number)),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(controller: maxProductsController, label: strings.t('plan_max_products'), keyboardType: TextInputType.number),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(controller: featuresController, label: strings.t('plan_features'), maxLines: 3),
                ],
              ),
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(strings.t('cancel'))),
          ElevatedButton(
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.pop(dialogContext, true);
            },
            child: Text(strings.t('save')),
          ),
        ],
      ),
    );
    if (saved != true || !mounted) return;
    try {
      final repo = context.read<SubscriptionPlanRepository>();
      final features = featuresController.text
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (plan == null) {
        await repo.createPlan(
          code: codeController.text.trim(),
          name: nameController.text.trim().isEmpty ? nameArController.text.trim() : nameController.text.trim(),
          nameAr: nameArController.text.trim(),
          price: double.tryParse(priceController.text.trim()) ?? 0,
          durationDays: int.tryParse(daysController.text.trim()) ?? 30,
          maxUsers: int.tryParse(maxUsersController.text.trim()) ?? 3,
          maxSubscribers: int.tryParse(maxSubsController.text.trim()) ?? 100,
          maxProducts: int.tryParse(maxProductsController.text.trim()) ?? 500,
          features: features,
        );
      } else {
        await repo.updatePlan(
          plan.copyWith(
            nameAr: nameArController.text.trim(),
            price: double.tryParse(priceController.text.trim()) ?? plan.price,
            durationDays: int.tryParse(daysController.text.trim()) ?? plan.durationDays,
            maxUsers: int.tryParse(maxUsersController.text.trim()) ?? plan.maxUsers,
            maxSubscribers: int.tryParse(maxSubsController.text.trim()) ?? plan.maxSubscribers,
            maxProducts: int.tryParse(maxProductsController.text.trim()) ?? plan.maxProducts,
            features: features,
          ),
        );
      }
      if (!mounted) return;
      showAppSnackBar(context, strings.t('plan_saved'), type: AppSnackType.success);
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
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
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(strings.t('plans_title'),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              ),
              AppPrimaryButton(label: strings.t('add_plan'), icon: Icons.add, onPressed: () => _openEditor()),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? LoadingState(message: strings.t('loading'))
              : _plans.isEmpty
                  ? EmptyState(icon: Icons.card_membership_outlined, title: strings.t('plans_title'))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      itemCount: _plans.length,
                      itemBuilder: (context, index) {
                        final plan = _plans[index];
                        return AppCard(
                          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                          padding: const EdgeInsets.all(AppSpacing.md),
                          onTap: () => _openEditor(plan: plan),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Text(plan.nameAr,
                                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                                  ),
                                  StatusBadge(
                                    label: strings.t('plan_active'),
                                    color: plan.isActive ? colors.success : colors.muted,
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              InfoRow(label: strings.t('plan_price'), value: Formatters.money(plan.price)),
                              InfoRow(label: strings.t('plan_duration_days'), value: '${plan.durationDays}'),
                              InfoRow(label: strings.t('plan_max_subscribers'), value: '${plan.maxSubscribers}'),
                              if (plan.features.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    plan.features.join(' • '),
                                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.muted),
                                  ),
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
