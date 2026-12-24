import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/cheque_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/extras_v5_strings.dart';
import '../../models/cheque_installment.dart';
import '../../state/branch_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/loading_state.dart';
import '../../widgets/section_header.dart';
import '../../widgets/stat_card.dart';
import '../../widgets/status_badge.dart';

/// تبويب أقساط العملاء مع السداد الجزئي.
class InstallmentsTab extends StatefulWidget {
  const InstallmentsTab({super.key});

  @override
  State<InstallmentsTab> createState() => _InstallmentsTabState();
}

class _InstallmentsTabState extends State<InstallmentsTab> {
  late final ChequeRepository _repo;
  List<CustomerInstallment> _items = <CustomerInstallment>[];
  Map<String, double> _summary = <String, double>{};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _repo = ChequeRepository(context.read<AppDatabase>());
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final list = await _repo.listInstallments(branchId: branchId);
      final summary = await _repo.installmentSummary(branchId: branchId);
      if (!mounted) return;
      setState(() {
        _items = list;
        _summary = summary;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _statusLabel(AppStrings strings, CustomerInstallment item) {
    switch (item.computedStatus) {
      case 'paid':
        return v5Text(strings, 'x5_inst_paid');
      case 'partial':
        return v5Text(strings, 'x5_inst_partial');
      case 'cancelled':
        return v5Text(strings, 'x5_chq_cancelled');
      default:
        return v5Text(strings, 'x5_chq_pending');
    }
  }

  Color _statusColor(AppColors colors, CustomerInstallment item) {
    switch (item.computedStatus) {
      case 'paid':
        return colors.success;
      case 'partial':
        return colors.info;
      case 'cancelled':
        return colors.muted;
      default:
        return item.isOverdue ? colors.danger : colors.warning;
    }
  }

  Future<void> _openEditor([CustomerInstallment? item]) async {
    final strings = context.s;
    final branchId = context.read<BranchState>().currentBranchId;
    final nameController = TextEditingController(text: item?.customerName ?? '');
    final titleController = TextEditingController(text: item?.title ?? '');
    final amountController =
        TextEditingController(text: item == null ? '' : item.amount.toStringAsFixed(2));
    final notesController = TextEditingController(text: item?.notes ?? '');
    var dueDate = item?.dueDate ?? DateTime.now();
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(v5Text(strings, item == null ? 'x5_add_installment' : 'x5_edit_installment')),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  AppTextField(
                    controller: nameController,
                    label: v5Text(strings, 'x5_customer_name'),
                    icon: Icons.person_outline,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: titleController,
                    label: v5Text(strings, 'x5_title'),
                    icon: Icons.description_outlined,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: amountController,
                    label: v5Text(strings, 'x5_amount'),
                    icon: Icons.payments_outlined,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.event_outlined),
                    label: Text('${v5Text(strings, 'x5_due_date')}: ${Formatters.date(dueDate)}'),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: dialogContext,
                        initialDate: dueDate,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                        helpText: v5Text(strings, 'x5_pick_date'),
                      );
                      if (picked != null) setDialogState(() => dueDate = picked);
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: notesController,
                    label: strings.t('notes'),
                    icon: Icons.notes_outlined,
                    maxLines: 2,
                  ),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            if (item?.id != null)
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, 'delete'),
                child: Text(strings.t('delete')),
              ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'cancel'),
              child: Text(strings.t('cancel')),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, 'save'),
              child: Text(strings.t('save')),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'delete' && item?.id != null) {
      final confirmed = await showConfirmDialog(
        context,
        title: strings.t('delete'),
        message: v5Text(strings, 'x5_delete_confirm'),
        confirmLabel: strings.t('delete'),
        cancelLabel: strings.t('cancel'),
        danger: true,
      );
      if (!confirmed) return;
      await _repo.deleteInstallment(item!.id!);
      await _load();
      return;
    }
    if (action != 'save') return;
    try {
      final amount = double.tryParse(amountController.text.trim().replaceAll(',', '.')) ?? 0;
      final entry = CustomerInstallment(
        id: item?.id,
        subscriberId: item?.subscriberId,
        customerName: nameController.text.trim(),
        title: titleController.text.trim(),
        amount: amount,
        paidAmount: item?.paidAmount ?? 0,
        dueDate: dueDate,
        status: item?.status ?? 'pending',
        notes: notesController.text.trim().isEmpty ? null : notesController.text.trim(),
        branchId: branchId,
        createdAt: item?.createdAt ?? DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await _repo.saveInstallment(entry);
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _pay(CustomerInstallment item) async {
    final strings = context.s;
    if (item.id == null) return;
    final controller = TextEditingController(
      text: item.remaining > 0 ? item.remaining.toStringAsFixed(2) : '',
    );
    final amount = await showDialog<double>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(v5Text(strings, 'x5_pay')),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: v5Text(strings, 'x5_pay_amount')),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(strings.t('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(
              dialogContext,
              double.tryParse(controller.text.trim().replaceAll(',', '.')),
            ),
            child: Text(v5Text(strings, 'x5_pay')),
          ),
        ],
      ),
    );
    if (amount == null || amount <= 0 || !mounted) return;
    try {
      await _repo.payInstallment(item.id!, amount);
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    if (_loading) return const LoadingState();
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: <Widget>[
        SectionHeader(
          title: v5Text(strings, 'x5_installments_tab'),
          icon: Icons.calendar_month_outlined,
          actionLabel: v5Text(strings, 'x5_add_installment'),
          onAction: () => _openEditor(),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: <Widget>[
            SizedBox(
              width: 165,
              child: StatCard(
                title: v5Text(strings, 'x5_total_remaining'),
                value: Formatters.money(_summary['remaining'] ?? 0),
                icon: Icons.hourglass_bottom,
                color: colors.info,
              ),
            ),
            SizedBox(
              width: 165,
              child: StatCard(
                title: v5Text(strings, 'x5_overdue'),
                value: Formatters.money(_summary['overdue'] ?? 0),
                icon: Icons.warning_amber_outlined,
                color: colors.danger,
              ),
            ),
            SizedBox(
              width: 165,
              child: StatCard(
                title: v5Text(strings, 'x5_collected'),
                value: Formatters.money(_summary['collected'] ?? 0),
                icon: Icons.savings_outlined,
                color: colors.success,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        if (_items.isEmpty)
          EmptyState(
            icon: Icons.calendar_month_outlined,
            title: v5Text(strings, 'x5_no_installments'),
            actionLabel: v5Text(strings, 'x5_add_installment'),
            onAction: () => _openEditor(),
          )
        else
          for (final item in _items)
            AppCard(
              margin: const EdgeInsets.only(bottom: AppSpacing.sm),
              onTap: () => _openEditor(item),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '${item.customerName} • ${item.title}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${v5Text(strings, 'x5_remaining')}: ${Formatters.money(item.remaining)} / ${Formatters.money(item.amount)} • ${Formatters.date(item.dueDate)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (item.isOverdue)
                          Text(
                            v5Text(strings, 'x5_overdue'),
                            style: TextStyle(color: colors.danger, fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                      ],
                    ),
                  ),
                  StatusBadge(label: _statusLabel(strings, item), color: _statusColor(colors, item)),
                  if (item.computedStatus != 'paid' && item.computedStatus != 'cancelled')
                    IconButton(
                      tooltip: v5Text(strings, 'x5_pay'),
                      icon: const Icon(Icons.payments_outlined),
                      onPressed: () => _pay(item),
                    ),
                ],
              ),
            ),
      ],
    );
  }
}
