import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/accounting_repository.dart';
import '../../l10n/accounting_strings.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/user_activity_strings.dart';
import '../../services/accounting/ledger.dart';
import '../../state/branch_state.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_snackbar.dart';
import 'expense_form_sheet.dart';

/// تبويب المصروفات التشغيلية: إضافة، اعتماد/رفض، وحذف مع تفصيل حسب البند.
class ExpensesTab extends StatefulWidget {
  const ExpensesTab({
    super.key,
    required this.repo,
    required this.revision,
    required this.onChanged,
  });

  final AccountingRepository repo;
  final int revision;
  final VoidCallback onChanged;

  @override
  State<ExpensesTab> createState() => _ExpensesTabState();
}

class _ExpensesTabState extends State<ExpensesTab> {
  bool _loading = true;
  List<Expense> _all = <Expense>[];
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ExpensesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) _load();
  }

  Future<void> _load() async {
    try {
      final rows = await widget.repo.listExpenses();
      if (!mounted) return;
      setState(() {
        _all = rows;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _shiftMonth(int delta) {
    setState(() => _month = DateTime(_month.year, _month.month + delta));
  }

  Future<void> _add() async {
    final branchId = context.read<BranchState>().currentBranchId;
    final expense = await ExpenseFormSheet.show(context, branchId: branchId);
    if (expense == null) return;
    try {
      await widget.repo.addExpense(expense);
      await _load();
      widget.onChanged();
      if (mounted) {
        showAppSnackBar(
          context,
          accountingText(context, 'acc_saved'),
          type: AppSnackType.success,
        );
      }
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _setStatus(Expense expense, ExpenseStatus status) async {
    final id = expense.id;
    if (id == null) return;
    await widget.repo.updateExpenseStatus(id, status);
    await _load();
    widget.onChanged();
  }

  Future<void> _delete(Expense expense) async {
    final id = expense.id;
    if (id == null) return;
    await widget.repo.deleteExpense(id);
    await _load();
    widget.onChanged();
  }

  String _dateText(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final monthExpenses = expensesInMonth(_all, _month);
    final total = totalExpenses(monthExpenses);
    final breakdown = expensesByCategory(monthExpenses);
    final monthLabel =
        '${_month.year}-${_month.month.toString().padLeft(2, '0')}';
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Row(
          children: <Widget>[
            IconButton(
              onPressed: () => _shiftMonth(-1),
              icon: const Icon(Icons.chevron_right),
            ),
            Expanded(
              child: Center(
                child: Text(
                  monthLabel,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            IconButton(
              onPressed: () => _shiftMonth(1),
              icon: const Icon(Icons.chevron_left),
            ),
          ],
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  '${accountingText(context, 'acc_total')}: ${Formatters.money(total)}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                if (breakdown.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (final entry in breakdown.entries)
                        Chip(
                          label: Text(
                            '${expenseCategoryLabel(context, entry.key)}: ${Formatters.money(entry.value)}',
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ElevatedButton.icon(
            onPressed: _add,
            icon: const Icon(Icons.add),
            label: Text(accountingText(context, 'exp_new')),
          ),
        ),
        const SizedBox(height: 8),
        if (monthExpenses.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(child: Text(accountingText(context, 'acc_empty'))),
          )
        else
          for (final expense in monthExpenses)
            Card(
              child: ListTile(
                title: Text(
                  '${expenseCategoryLabel(context, expense.category)} - ${Formatters.money(expense.amount)}',
                ),
                subtitle: Text(
                  '${_dateText(expense.date)} • ${expenseStatusLabel(context, expense.status)}${expense.note == null || expense.note!.isEmpty ? '' : ' • ${expense.note}'}${(expense.userName ?? '').trim().isEmpty ? '' : ' • ${userActivityText(context.s, 'by_label')}: ${expense.userName!.trim()}'}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (expense.status == ExpenseStatus.pending) ...<Widget>[
                      IconButton(
                        icon: const Icon(Icons.check),
                        tooltip: accountingText(context, 'exp_approve'),
                        onPressed: () =>
                            _setStatus(expense, ExpenseStatus.approved),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        tooltip: accountingText(context, 'exp_reject'),
                        onPressed: () =>
                            _setStatus(expense, ExpenseStatus.rejected),
                      ),
                    ],
                    IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: accountingText(context, 'acc_delete'),
                      onPressed: () => _delete(expense),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}
