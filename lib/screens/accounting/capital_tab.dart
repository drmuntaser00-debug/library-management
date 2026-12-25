import 'package:flutter/material.dart';

import '../../data/repositories/accounting_repository.dart';
import '../../l10n/accounting_strings.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/user_activity_strings.dart';
import '../../services/accounting/ledger.dart';
import '../../utils/formatters.dart';

/// تبويب رأس المال: الافتتاحي والضخ والمسحوبات وقيمة المخزون بالتكلفة.
class CapitalTab extends StatefulWidget {
  const CapitalTab({
    super.key,
    required this.repo,
    required this.revision,
    required this.onChanged,
  });

  final AccountingRepository repo;
  final int revision;
  final VoidCallback onChanged;

  @override
  State<CapitalTab> createState() => _CapitalTabState();
}

class _CapitalTabState extends State<CapitalTab> {
  bool _loading = true;
  List<CapitalMovement> _movements = <CapitalMovement>[];
  double _inventory = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant CapitalTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) _load();
  }

  Future<void> _load() async {
    try {
      final movements = await widget.repo.listCapitalMovements();
      final inventory = await widget.repo.inventoryCostValue();
      if (!mounted) return;
      setState(() {
        _movements = movements;
        _inventory = inventory;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _add() async {
    final movement = await showDialog<CapitalMovement>(
      context: context,
      builder: (dialogContext) => const _CapitalFormDialog(),
    );
    if (movement == null) return;
    await widget.repo.addCapitalMovement(
      type: movement.type,
      amount: movement.amount,
      date: movement.date,
      note: movement.note,
    );
    await _load();
    widget.onChanged();
  }

  Future<void> _delete(CapitalMovement movement) async {
    final id = movement.id;
    if (id == null) return;
    await widget.repo.deleteCapitalMovement(id);
    await _load();
    widget.onChanged();
  }

  Widget _row(BuildContext context, String label, double value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Text(label),
          Text(Formatters.money(value), style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final account = widget.repo.buildCapitalAccount(
      movements: _movements,
      inventoryValue: _inventory,
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _row(context, accountingText(context, 'cap_opening'), account.openingCapital),
                _row(context, accountingText(context, 'cap_injections'), account.injections),
                _row(context, accountingText(context, 'cap_inventory'), account.inventoryValue),
                _row(context, accountingText(context, 'cap_total'), account.totalCapital),
                const Divider(),
                _row(context, accountingText(context, 'cap_withdrawals'), account.withdrawals),
                _row(context, accountingText(context, 'cap_equity'), account.ownerEquity),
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
            label: Text(accountingText(context, 'cap_add')),
          ),
        ),
        const SizedBox(height: 8),
        if (_movements.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(child: Text(accountingText(context, 'acc_empty'))),
          )
        else
          for (final movement in _movements)
            Card(
              child: ListTile(
                title: Text(
                  '${capitalTypeLabel(context, movement.type)} - ${Formatters.money(movement.amount)}',
                ),
                subtitle: Text(
                  '${movement.date.year}-${movement.date.month.toString().padLeft(2, '0')}-${movement.date.day.toString().padLeft(2, '0')}${movement.note == null || movement.note!.isEmpty ? '' : ' • ${movement.note}'}${(movement.userName ?? '').trim().isEmpty ? '' : ' • ${userActivityText(context.s, 'by_label')}: ${movement.userName!.trim()}'}',
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: accountingText(context, 'acc_delete'),
                  onPressed: () => _delete(movement),
                ),
              ),
            ),
      ],
    );
  }
}

/// نافذة إضافة حركة رأس مال (نوع، مبلغ، تاريخ، ملاحظة).
class _CapitalFormDialog extends StatefulWidget {
  const _CapitalFormDialog();

  @override
  State<_CapitalFormDialog> createState() => _CapitalFormDialogState();
}

class _CapitalFormDialogState extends State<_CapitalFormDialog> {
  final TextEditingController _amount = TextEditingController();
  final TextEditingController _note = TextEditingController();
  String _type = 'injection';
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(accountingText(context, 'cap_add')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          DropdownButton<String>(
            isExpanded: true,
            value: _type,
            items: <DropdownMenuItem<String>>[
              DropdownMenuItem<String>(
                value: 'opening',
                child: Text(accountingText(context, 'cap_opening_type')),
              ),
              DropdownMenuItem<String>(
                value: 'injection',
                child: Text(accountingText(context, 'cap_injection')),
              ),
              DropdownMenuItem<String>(
                value: 'withdrawal',
                child: Text(accountingText(context, 'cap_withdrawal')),
              ),
            ],
            onChanged: (value) => setState(() => _type = value ?? _type),
          ),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: accountingText(context, 'exp_amount')),
          ),
          TextField(
            controller: _note,
            decoration: InputDecoration(labelText: accountingText(context, 'exp_note')),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(accountingText(context, 'acc_cancel')),
        ),
        ElevatedButton(
          onPressed: () {
            final value = double.tryParse(_amount.text.trim());
            if (value == null || value <= 0) return;
            final note = _note.text.trim();
            Navigator.of(context).pop(
              CapitalMovement(
                type: _type,
                amount: value,
                date: _date,
                note: note.isEmpty ? null : note,
              ),
            );
          },
          child: Text(accountingText(context, 'acc_save')),
        ),
      ],
    );
  }
}
