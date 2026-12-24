import 'package:flutter/material.dart';

import '../../l10n/accounting_strings.dart';
import '../../services/accounting/ledger.dart';

/// نموذج إضافة مصروف تشغيلي: البند، المبلغ، التاريخ، ملاحظة، وحالة الدفع.
class ExpenseFormSheet extends StatefulWidget {
  const ExpenseFormSheet({super.key, this.branchId});

  final int? branchId;

  static Future<Expense?> show(BuildContext context, {int? branchId}) {
    return showModalBottomSheet<Expense>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
        ),
        child: ExpenseFormSheet(branchId: branchId),
      ),
    );
  }

  @override
  State<ExpenseFormSheet> createState() => _ExpenseFormSheetState();
}

class _ExpenseFormSheetState extends State<ExpenseFormSheet> {
  final TextEditingController _amount = TextEditingController();
  final TextEditingController _note = TextEditingController();
  ExpenseCategory _category = ExpenseCategory.electricity;
  ExpenseStatus _status = ExpenseStatus.paid;
  DateTime _date = DateTime.now();
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = picked);
  }

  void _submit() {
    final value = double.tryParse(_amount.text.trim());
    if (value == null || value <= 0) {
      setState(() => _error = accountingText(context, 'exp_invalid_amount'));
      return;
    }
    final note = _note.text.trim();
    Navigator.of(context).pop(
      Expense(
        category: _category,
        amount: value,
        date: _date,
        branchId: widget.branchId,
        note: note.isEmpty ? null : note,
        status: _status,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dateText =
        '${_date.year}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              accountingText(context, 'exp_new'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(accountingText(context, 'exp_category')),
                ),
                Expanded(
                  flex: 2,
                  child: DropdownButton<ExpenseCategory>(
                    isExpanded: true,
                    value: _category,
                    items: <DropdownMenuItem<ExpenseCategory>>[
                      for (final category in ExpenseCategory.values)
                        DropdownMenuItem<ExpenseCategory>(
                          value: category,
                          child: Text(expenseCategoryLabel(context, category)),
                        ),
                    ],
                    onChanged: (value) =>
                        setState(() => _category = value ?? _category),
                  ),
                ),
              ],
            ),
            TextField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: accountingText(context, 'exp_amount'),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(accountingText(context, 'exp_date')),
                ),
                Expanded(
                  flex: 2,
                  child: TextButton(
                    onPressed: _pickDate,
                    child: Text(dateText),
                  ),
                ),
              ],
            ),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(accountingText(context, 'exp_status')),
                ),
                Expanded(
                  flex: 2,
                  child: DropdownButton<ExpenseStatus>(
                    isExpanded: true,
                    value: _status,
                    items: <DropdownMenuItem<ExpenseStatus>>[
                      DropdownMenuItem<ExpenseStatus>(
                        value: ExpenseStatus.paid,
                        child: Text(accountingText(context, 'st_paid')),
                      ),
                      DropdownMenuItem<ExpenseStatus>(
                        value: ExpenseStatus.pending,
                        child: Text(accountingText(context, 'st_pending')),
                      ),
                    ],
                    onChanged: (value) =>
                        setState(() => _status = value ?? _status),
                  ),
                ),
              ],
            ),
            TextField(
              controller: _note,
              decoration: InputDecoration(
                labelText: accountingText(context, 'exp_note'),
              ),
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(accountingText(context, 'acc_cancel')),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _submit,
                  child: Text(accountingText(context, 'acc_save')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
