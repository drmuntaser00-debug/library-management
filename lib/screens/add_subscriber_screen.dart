import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/subscriber_repository.dart';
import '../data/repositories/subscription_plan_repository.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../state/branch_state.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_dropdown.dart';
import '../widgets/app_page.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/app_text_field.dart';
import '../widgets/primary_button.dart';
import '../widgets/secondary_button.dart';

class AddSubscriberScreen extends StatefulWidget {
  const AddSubscriberScreen({super.key, this.client});

  final Subscriber? client;

  @override
  State<AddSubscriberScreen> createState() => _AddSubscriberScreenState();
}

class _AddSubscriberScreenState extends State<AddSubscriberScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _amountController = TextEditingController();
  String _selectedStatus = 'active';
  DateTime _selectedEndDate = DateTime.now().add(const Duration(days: 30));
  int? _selectedPlanId;
  List<SubscriptionPlan> _plans = <SubscriptionPlan>[];
  bool _isLoading = false;
  bool _plansLoading = true;

  bool get isEditing => widget.client != null;

  @override
  void initState() {
    super.initState();
    final client = widget.client;
    if (client != null) {
      _nameController.text = client.name;
      _phoneController.text = client.phone ?? '';
      _notesController.text = client.notes ?? '';
      _selectedStatus = client.status;
      _selectedEndDate = client.endDate ?? DateTime.now().add(const Duration(days: 30));
      _selectedPlanId = client.planId;
      final amount = client.subscriptionAmount > 0 ? client.subscriptionAmount : 100.0;
      _amountController.text = amount.toStringAsFixed(2);
    } else {
      _amountController.text = '100.00';
    }
    _loadPlans();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _notesController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _loadPlans() async {
    try {
      final repo = context.read<SubscriptionPlanRepository>();
      final plans = await repo.list(onlyActive: true);
      if (!mounted) return;
      setState(() {
        _plans = plans;
        _plansLoading = false;
        if (!isEditing && plans.isNotEmpty && _selectedPlanId == null) {
          _applyPlan(plans.first, updateDate: true);
        }
      });
    } catch (_) {
      if (mounted) setState(() => _plansLoading = false);
    }
  }

  void _applyPlan(SubscriptionPlan plan, {required bool updateDate}) {
    _selectedPlanId = plan.id;
    _amountController.text = plan.price.toStringAsFixed(2);
    if (updateDate) {
      _selectedEndDate = DateTime.now().add(Duration(days: plan.durationDays));
    }
  }

  Future<void> _selectEndDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedEndDate.isBefore(now) ? now : _selectedEndDate,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 3650)),
    );
    if (picked != null && mounted) {
      setState(() => _selectedEndDate = picked);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final strings = context.s;
    final repo = context.read<SubscriberRepository>();
    final branchId = context.read<BranchState>().currentBranchId;
    setState(() => _isLoading = true);
    try {
      SubscriptionPlan? plan;
      for (final p in _plans) {
        if (p.id == _selectedPlanId) plan = p;
      }
      final amount = double.tryParse(_amountController.text.trim()) ?? 0;
      if (isEditing) {
        final editing = widget.client!;
        await repo.update(
          editing.copyWith(
            name: _nameController.text.trim(),
            phone: _phoneController.text.trim(),
            notes: _notesController.text.trim(),
            status: _selectedStatus,
            planId: _selectedPlanId ?? editing.planId,
            subscriptionType: plan?.nameAr ?? editing.subscriptionType,
            subscriptionAmount: amount,
            endDate: _selectedEndDate,
          ),
        );
        if (!mounted) return;
        showAppSnackBar(context, strings.t('subscriber_updated'), type: AppSnackType.success);
      } else {
        await repo.createSubscriber(
          name: _nameController.text.trim(),
          phone: _phoneController.text.trim(),
          notes: _notesController.text.trim(),
          status: _selectedStatus,
          planId: _selectedPlanId,
          subscriptionType: plan?.nameAr,
          subscriptionAmount: amount,
          endDate: _selectedEndDate,
          branchId: branchId,
        );
        if (!mounted) return;
        showAppSnackBar(context, strings.t('subscriber_saved'), type: AppSnackType.success);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    return AppPage(
      title: strings.t(isEditing ? 'edit_subscriber' : 'add_subscriber'),
      body: SingleChildScrollView(
        child: AppContent(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    AppTextField(
                      controller: _nameController,
                      label: strings.t('full_name'),
                      icon: Icons.person,
                      enabled: !_isLoading,
                      validator: (value) =>
                          (value == null || value.trim().isEmpty) ? strings.t('required_field') : null,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(
                      controller: _phoneController,
                      label: strings.t('phone'),
                      hint: strings.t('phone_hint'),
                      icon: Icons.phone_outlined,
                      keyboardType: TextInputType.phone,
                      enabled: !_isLoading,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Text(strings.t('subscription_details'),
                              style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: AppSpacing.md),
                          if (!_plansLoading && _plans.isNotEmpty) ...<Widget>[
                            AppDropdownField<int>(
                              value: _selectedPlanId,
                              label: strings.t('plan_type'),
                              icon: Icons.card_membership_outlined,
                              items: <DropdownMenuItem<int>>[
                                for (final plan in _plans.where((p) => p.id != null))
                                  DropdownMenuItem<int>(
                                    value: plan.id,
                                    child: Text(
                                      '${plan.nameAr} - ${Formatters.money(plan.price)} (${plan.durationDays})',
                                    ),
                                  ),
                              ],
                              onChanged: _isLoading
                                  ? null
                                  : (value) {
                                      for (final plan in _plans) {
                                        if (plan.id == value) {
                                          setState(() => _applyPlan(plan, updateDate: !isEditing));
                                        }
                                      }
                                    },
                            ),
                            const SizedBox(height: AppSpacing.md),
                          ],
                          AppTextField(
                            controller: _amountController,
                            label: strings.t('subscription_amount'),
                            icon: Icons.monetization_on_outlined,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            enabled: !_isLoading,
                            validator: (value) {
                              final amount = double.tryParse(value?.trim() ?? '');
                              if (amount == null || amount < 0) return strings.t('invalid_number');
                              return null;
                            },
                          ),
                          const SizedBox(height: AppSpacing.md),
                          OutlinedButton.icon(
                            onPressed: _selectEndDate,
                            icon: const Icon(Icons.calendar_today_outlined),
                            label: Text(
                              '${strings.t('end_date')}: ${Formatters.date(_selectedEndDate)}',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    AppDropdownField<String>(
                      value: _selectedStatus,
                      label: strings.t('status_label'),
                      icon: Icons.verified_outlined,
                      items: <DropdownMenuItem<String>>[
                        DropdownMenuItem<String>(value: 'active', child: Text(strings.t('status_active'))),
                        DropdownMenuItem<String>(value: 'expired', child: Text(strings.t('status_expired'))),
                        DropdownMenuItem<String>(value: 'pending', child: Text(strings.t('status_pending'))),
                      ],
                      onChanged: (value) => setState(() => _selectedStatus = value ?? 'active'),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(
                      controller: _notesController,
                      label: strings.t('notes'),
                      icon: Icons.notes_outlined,
                      maxLines: 3,
                      enabled: !_isLoading,
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: AppPrimaryButton(
                            label: strings.t(isEditing ? 'save_changes' : 'save'),
                            icon: Icons.save_outlined,
                            loading: _isLoading,
                            onPressed: _save,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: AppSecondaryButton(
                            label: strings.t('cancel'),
                            icon: Icons.close,
                            onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
