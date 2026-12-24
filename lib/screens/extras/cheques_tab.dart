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

/// تبويب الشيكات الآجلة (واردة وصادرة) مع التحصيل والترحيل.
class ChequesTab extends StatefulWidget {
  const ChequesTab({super.key});

  @override
  State<ChequesTab> createState() => _ChequesTabState();
}

class _ChequesTabState extends State<ChequesTab> {
  late final ChequeRepository _repo;
  List<PostdatedCheque> _cheques = <PostdatedCheque>[];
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
      final list = await _repo.listCheques(branchId: branchId);
      final summary = await _repo.chequeSummary(branchId: branchId);
      if (!mounted) return;
      setState(() {
        _cheques = list;
        _summary = summary;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _statusLabel(AppStrings strings, String status) {
    switch (status) {
      case 'cleared':
        return v5Text(strings, 'x5_chq_cleared');
      case 'bounced':
        return v5Text(strings, 'x5_chq_bounced');
      case 'cancelled':
        return v5Text(strings, 'x5_chq_cancelled');
      default:
        return v5Text(strings, 'x5_chq_pending');
    }
  }

  Color _statusColor(AppColors colors, String status) {
    switch (status) {
      case 'cleared':
        return colors.success;
      case 'bounced':
        return colors.danger;
      case 'cancelled':
        return colors.muted;
      default:
        return colors.warning;
    }
  }

  Future<void> _openEditor([PostdatedCheque? cheque]) async {
    final strings = context.s;
    final branchId = context.read<BranchState>().currentBranchId;
    final partyController = TextEditingController(text: cheque?.partyName ?? '');
    final amountController =
        TextEditingController(text: cheque == null ? '' : cheque.amount.toStringAsFixed(2));
    final numberController = TextEditingController(text: cheque?.chequeNumber ?? '');
    final bankController = TextEditingController(text: cheque?.bankName ?? '');
    final notesController = TextEditingController(text: cheque?.notes ?? '');
    var direction = cheque?.direction ?? 'in';
    var dueDate = cheque?.dueDate ?? DateTime.now().add(const Duration(days: 30));
    final saved = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(v5Text(strings, cheque == null ? 'x5_add_cheque' : 'x5_edit_cheque')),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  SegmentedButton<String>(
                    segments: <ButtonSegment<String>>[
                      ButtonSegment<String>(
                        value: 'in',
                        label: Text(v5Text(strings, 'x5_cheque_in'), overflow: TextOverflow.ellipsis),
                      ),
                      ButtonSegment<String>(
                        value: 'out',
                        label: Text(v5Text(strings, 'x5_cheque_out'), overflow: TextOverflow.ellipsis),
                      ),
                    ],
                    selected: <String>{direction},
                    onSelectionChanged: (values) => setDialogState(() => direction = values.first),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: partyController,
                    label: v5Text(strings, 'x5_party_name'),
                    icon: Icons.person_outline,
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
                    controller: numberController,
                    label: v5Text(strings, 'x5_cheque_number'),
                    icon: Icons.confirmation_number_outlined,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: bankController,
                    label: v5Text(strings, 'x5_bank_name'),
                    icon: Icons.account_balance_outlined,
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
            if (cheque?.id != null)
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
    if (saved == 'delete' && cheque?.id != null) {
      final confirmed = await showConfirmDialog(
        context,
        title: strings.t('delete'),
        message: v5Text(strings, 'x5_delete_confirm'),
        confirmLabel: strings.t('delete'),
        cancelLabel: strings.t('cancel'),
        danger: true,
      );
      if (!confirmed) return;
      await _repo.deleteCheque(cheque!.id!);
      await _load();
      return;
    }
    if (saved != 'save') return;
    try {
      final amount = double.tryParse(amountController.text.trim().replaceAll(',', '.')) ?? 0;
      final item = PostdatedCheque(
        id: cheque?.id,
        direction: direction,
        partyName: partyController.text.trim(),
        amount: amount,
        dueDate: dueDate,
        chequeNumber: numberController.text.trim().isEmpty ? null : numberController.text.trim(),
        bankName: bankController.text.trim().isEmpty ? null : bankController.text.trim(),
        status: cheque?.status ?? 'pending',
        notes: notesController.text.trim().isEmpty ? null : notesController.text.trim(),
        branchId: branchId,
        createdAt: cheque?.createdAt ?? DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await _repo.saveCheque(item);
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _changeStatus(PostdatedCheque cheque, String status) async {
    if (cheque.id == null) return;
    await _repo.setChequeStatus(cheque.id!, status);
    await _load();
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
          title: v5Text(strings, 'x5_cheques_tab'),
          icon: Icons.request_quote_outlined,
          actionLabel: v5Text(strings, 'x5_add_cheque'),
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
                title: v5Text(strings, 'x5_cheques_summary_in'),
                value: Formatters.money(_summary['incoming'] ?? 0),
                icon: Icons.south_west,
                color: colors.success,
              ),
            ),
            SizedBox(
              width: 165,
              child: StatCard(
                title: v5Text(strings, 'x5_cheques_summary_out'),
                value: Formatters.money(_summary['outgoing'] ?? 0),
                icon: Icons.north_east,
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
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        if (_cheques.isEmpty)
          EmptyState(
            icon: Icons.request_quote_outlined,
            title: v5Text(strings, 'x5_no_cheques'),
            actionLabel: v5Text(strings, 'x5_add_cheque'),
            onAction: () => _openEditor(),
          )
        else
          for (final cheque in _cheques)
            AppCard(
              margin: const EdgeInsets.only(bottom: AppSpacing.sm),
              onTap: () => _openEditor(cheque),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '${cheque.partyName} • ${Formatters.money(cheque.amount)}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${v5Text(strings, cheque.isIncoming ? 'x5_cheque_in' : 'x5_cheque_out')} • ${Formatters.date(cheque.dueDate)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (cheque.isOverdue)
                          Text(
                            v5Text(strings, 'x5_overdue'),
                            style: TextStyle(color: colors.danger, fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                      ],
                    ),
                  ),
                  StatusBadge(
                    label: _statusLabel(strings, cheque.status),
                    color: _statusColor(colors, cheque.status),
                  ),
                  if (cheque.status == 'pending')
                    PopupMenuButton<String>(
                      tooltip: strings.t('actions'),
                      onSelected: (value) => _changeStatus(cheque, value),
                      itemBuilder: (_) => <PopupMenuEntry<String>>[
                        PopupMenuItem<String>(
                          value: 'cleared',
                          child: Text(v5Text(strings, 'x5_mark_cleared')),
                        ),
                        PopupMenuItem<String>(
                          value: 'bounced',
                          child: Text(v5Text(strings, 'x5_mark_bounced')),
                        ),
                        PopupMenuItem<String>(
                          value: 'cancelled',
                          child: Text(v5Text(strings, 'x5_mark_cancelled')),
                        ),
                      ],
                    ),
                ],
              ),
            ),
      ],
    );
  }
}
