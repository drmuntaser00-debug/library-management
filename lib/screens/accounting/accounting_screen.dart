import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/accounting_repository.dart';
import '../../l10n/accounting_strings.dart';
import '../../services/security/permissions.dart';
import '../../state/auth_state.dart';
import 'capital_tab.dart';
import 'cash_flow_tab.dart';
import 'expenses_tab.dart';
import 'income_statement_tab.dart';
import 'salaries_tab.dart';

/// كل شاشات المحاسبة: المصروفات، المرتبات، رأس المال، قائمة الدخل، والتدفق النقدي.
/// متاحة للمالك/المدير/المحاسب فقط (صلاحية عرض التقارير).
class AccountingScreen extends StatefulWidget {
  const AccountingScreen({super.key});

  @override
  State<AccountingScreen> createState() => _AccountingScreenState();
}

class _AccountingScreenState extends State<AccountingScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 5, vsync: this);
  late final AccountingRepository _repo =
      AccountingRepository(context.read<AppDatabase>());
  int _revision = 0;

  void _refresh() {
    if (mounted) setState(() => _revision++);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.read<AuthState>().currentUser;
    final allowed = can(user, AppPermission.viewReports);
    return Scaffold(
      appBar: AppBar(
        title: Text(accountingText(context, 'accounting_title')),
        bottom: allowed
            ? TabBar(
                controller: _tabs,
                isScrollable: true,
                tabs: <Widget>[
                  Tab(text: accountingText(context, 'accounting_tab_expenses')),
                  Tab(text: accountingText(context, 'accounting_tab_salaries')),
                  Tab(text: accountingText(context, 'accounting_tab_capital')),
                  Tab(text: accountingText(context, 'accounting_tab_pl')),
                  Tab(text: accountingText(context, 'accounting_tab_cash')),
                ],
              )
            : null,
      ),
      body: allowed
          ? TabBarView(
              controller: _tabs,
              children: <Widget>[
                ExpensesTab(repo: _repo, revision: _revision, onChanged: _refresh),
                SalariesTab(repo: _repo, revision: _revision, onChanged: _refresh),
                CapitalTab(repo: _repo, revision: _revision, onChanged: _refresh),
                IncomeStatementTab(repo: _repo, revision: _revision),
                CashFlowTab(repo: _repo, revision: _revision),
              ],
            )
          : Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  accountingText(context, 'accounting_forbidden'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            ),
    );
  }
}
