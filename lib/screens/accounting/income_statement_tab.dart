import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/accounting_repository.dart';
import '../../data/repositories/product_repository.dart';
import '../../data/repositories/sales_repository.dart';
import '../../l10n/accounting_strings.dart';
import '../../services/accounting/ledger.dart';
import '../../state/branch_state.dart';
import '../../utils/formatters.dart';

/// تبويب قائمة الدخل: إيراد - تكلفة البضاعة المباعة - مصروفات تشغيلية = صافي الربح،
/// مع سلسلة آخر 6 شهور.
class IncomeStatementTab extends StatefulWidget {
  const IncomeStatementTab({super.key, required this.repo, required this.revision});

  final AccountingRepository repo;
  final int revision;

  @override
  State<IncomeStatementTab> createState() => _IncomeStatementTabState();
}

class _IncomeStatementTabState extends State<IncomeStatementTab> {
  bool _loading = true;
  IncomeStatement _statement =
      const IncomeStatement(revenue: 0, cogs: 0, operatingExpenses: 0);
  Map<String, IncomeStatement> _series = <String, IncomeStatement>{};
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant IncomeStatementTab oldWidget) {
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
      final salesRepo = context.read<SalesRepository>();
      final productRepo = context.read<ProductRepository>();
      final sales = await salesRepo.listSales(
        branchId: branchId,
        limit: 5000,
        completedOnly: true,
      );
      final items = await salesRepo.listAllItems(
        branchId: branchId,
        completedOnly: true,
      );
      final products = await productRepo.list(branchId: branchId);
      final expenses = await widget.repo.listExpenses(branchId: branchId);
      final statement = buildIncomeStatement(
        sales: sales,
        items: items,
        products: products,
        expenses: expenses,
        month: _month,
        branchId: branchId,
      );
      final series = incomeStatementsByMonth(
        sales: sales,
        items: items,
        products: products,
        expenses: expenses,
        months: 6,
        reference: _month,
      );
      if (!mounted) return;
      setState(() {
        _statement = statement;
        _series = series;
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
    final monthLabel =
        '${_month.year}-${_month.month.toString().padLeft(2, '0')}';
    final keys = _series.keys.toList()..sort();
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
                _row(context, accountingText(context, 'pl_revenue'), _statement.revenue),
                _row(context, accountingText(context, 'pl_cogs'), _statement.cogs),
                const Divider(),
                _row(context, accountingText(context, 'pl_gross'), _statement.grossProfit, bold: true),
                _row(context, accountingText(context, 'pl_opex'), _statement.operatingExpenses),
                const Divider(),
                _row(context, accountingText(context, 'pl_net'), _statement.netProfit, bold: true),
                const SizedBox(height: 4),
                Text(
                  '${accountingText(context, 'pl_gross_margin')}: ${_statement.grossMargin.toStringAsFixed(1)}%',
                ),
                Text(
                  '${accountingText(context, 'pl_net_margin')}: ${_statement.netMargin.toStringAsFixed(1)}%',
                ),
                const SizedBox(height: 4),
                Text(
                  _statement.isProfitable
                      ? accountingText(context, 'pl_profitable')
                      : accountingText(context, 'pl_loss'),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          accountingText(context, 'pl_monthly'),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        for (final key in keys)
          Card(
            child: ListTile(
              title: Text(key),
              subtitle: Text(
                '${accountingText(context, 'pl_revenue')}: ${Formatters.money(_series[key]!.revenue)} • ${accountingText(context, 'pl_net')}: ${Formatters.money(_series[key]!.netProfit)}',
              ),
            ),
          ),
      ],
    );
  }
}
