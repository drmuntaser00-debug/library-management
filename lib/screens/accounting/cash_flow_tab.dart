import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/accounting_repository.dart';
import '../../data/repositories/sales_repository.dart';
import '../../l10n/accounting_strings.dart';
import '../../services/accounting/ledger.dart';
import '../../state/branch_state.dart';
import '../../utils/formatters.dart';

/// تبويب التدفق النقدي: الداخل (مبيعات محصلة + ضخ رأس مال)
/// والخارج (مصروفات مدفوعة + مسحوبات المالك) والصافي.
class CashFlowTab extends StatefulWidget {
  const CashFlowTab({super.key, required this.repo, required this.revision});

  final AccountingRepository repo;
  final int revision;

  @override
  State<CashFlowTab> createState() => _CashFlowTabState();
}

class _CashFlowTabState extends State<CashFlowTab> {
  bool _loading = true;
  CashFlowSummary? _flow;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant CashFlowTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) _load();
  }

  void _shiftMonth(int delta) {
    setState(() => _month = DateTime(_month.year, _month.month + delta));
    _load();
  }

  Future<void> _load() async {
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final sales = await context.read<SalesRepository>().listSales(
        branchId: branchId,
        limit: 5000,
        completedOnly: true,
      );
      final expenses = await widget.repo.listExpenses(branchId: branchId);
      final movements = await widget.repo.listCapitalMovements();
      final flow = buildCashFlow(
        sales: sales,
        expenses: expenses,
        capitalInjections: widget.repo.capitalInMonth(movements, _month),
        withdrawals: widget.repo.withdrawalsInMonth(movements, _month),
        month: _month,
      );
      if (!mounted) return;
      setState(() {
        _flow = flow;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _row(BuildContext context, String label, double value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Text(label),
          Text(
            Formatters.money(value),
            style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final flow = _flow ??
        const CashFlowSummary(
          inflow: 0,
          outflow: 0,
          collectedFromSales: 0,
          capitalIn: 0,
          expensesOut: 0,
          withdrawalsOut: 0,
        );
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
                _row(context, accountingText(context, 'cf_sales_collected'), flow.collectedFromSales),
                _row(context, accountingText(context, 'cf_capital_in'), flow.capitalIn),
                _row(context, accountingText(context, 'cf_inflow'), flow.inflow, bold: true),
                const Divider(),
                _row(context, accountingText(context, 'cf_expenses_out'), flow.expensesOut),
                _row(context, accountingText(context, 'cf_withdrawals_out'), flow.withdrawalsOut),
                _row(context, accountingText(context, 'cf_outflow'), flow.outflow, bold: true),
                const Divider(),
                _row(context, accountingText(context, 'cf_net'), flow.net, bold: true),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
