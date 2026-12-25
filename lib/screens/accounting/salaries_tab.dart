import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/accounting_repository.dart';
import '../../data/repositories/employee_repository.dart';
import '../../l10n/accounting_strings.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/user_activity_strings.dart';
import '../../models/employee.dart';
import '../../services/accounting/ledger.dart';
import '../../services/security/permissions.dart';
import '../../state/auth_state.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_snackbar.dart';

/// تبويب المرتبات الشهرية: «اتصرفت الشهر ده» يتحول مصروفاً مدفوعاً،
/// و«تروح للمالية» يرجع طلب اعتماد يعتمده/يرفضه المدير أو المحاسب.
class SalariesTab extends StatefulWidget {
  const SalariesTab({
    super.key,
    required this.repo,
    required this.revision,
    required this.onChanged,
  });

  final AccountingRepository repo;
  final int revision;
  final VoidCallback onChanged;

  @override
  State<SalariesTab> createState() => _SalariesTabState();
}

class _SalariesTabState extends State<SalariesTab> {
  bool _loading = true;
  List<Employee> _employees = <Employee>[];
  List<MonthlySalary> _salaries = <MonthlySalary>[];
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant SalariesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) _load();
  }

  Future<void> _load() async {
    try {
      final employees = await context.read<EmployeeRepository>().list();
      final salaries = await widget.repo.listSalaries(month: _month);
      if (!mounted) return;
      setState(() {
        _employees = employees.where((e) => e.isActive).toList();
        _salaries = salaries;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _shiftMonth(int delta) {
    setState(() => _month = DateTime(_month.year, _month.month + delta));
    _load();
  }

  MonthlySalary? _salaryOf(Employee employee) {
    for (final salary in _salaries) {
      if (salary.employeeId == employee.id) return salary;
    }
    return null;
  }

  Future<void> _pay(Employee employee) async {
    final id = employee.id;
    if (id == null) return;
    await widget.repo.paySalaryNow(
      employeeId: id,
      employeeName: employee.name,
      month: _month,
      amount: employee.salary,
    );
    await _load();
    widget.onChanged();
  }

  Future<void> _request(Employee employee) async {
    final id = employee.id;
    if (id == null) return;
    await widget.repo.requestSalary(
      employeeId: id,
      employeeName: employee.name,
      month: _month,
      amount: employee.salary,
    );
    await _load();
    widget.onChanged();
  }

  Future<void> _approve(Employee employee) async {
    final id = employee.id;
    if (id == null) return;
    await widget.repo.approveSalaryRequest(id, _month);
    await _load();
    widget.onChanged();
    if (mounted) {
      showAppSnackBar(
        context,
        accountingText(context, 'acc_saved'),
        type: AppSnackType.success,
      );
    }
  }

  Future<void> _reject(Employee employee) async {
    final id = employee.id;
    if (id == null) return;
    await widget.repo.rejectSalaryRequest(id, _month);
    await _load();
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final user = context.read<AuthState>().currentUser;
    final canApprove = can(user, AppPermission.viewReports);
    final totalPaid = approvedSalariesTotal(_salaries, _month);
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
            child: Text(
              '${accountingText(context, 'sal_total_paid')}: ${Formatters.money(totalPaid)}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (_employees.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(child: Text(accountingText(context, 'sal_no_employees'))),
          )
        else
          for (final employee in _employees)
            Card(
              child: ListTile(
                title: Text(employee.name),
                subtitle: Text(
                  '${Formatters.money(employee.salary)} • ${salaryStatusLabel(context, _salaryOf(employee)?.status ?? SalaryStatus.unpaid)}${(_salaryOf(employee)?.userName ?? '').trim().isEmpty ? '' : ' • ${userActivityText(context.s, 'by_label')}: ${_salaryOf(employee)!.userName!.trim()}'}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (_salaryOf(employee)?.status == SalaryStatus.pendingApproval &&
                        canApprove) ...<Widget>[
                      IconButton(
                        icon: const Icon(Icons.check),
                        tooltip: accountingText(context, 'sal_approve'),
                        onPressed: () => _approve(employee),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        tooltip: accountingText(context, 'sal_reject'),
                        onPressed: () => _reject(employee),
                      ),
                    ],
                    if (_salaryOf(employee)?.status != SalaryStatus.approved)
                      Checkbox(
                        value: false,
                        onChanged: (value) {
                          if (value == true) _pay(employee);
                        },
                      ),
                    if (_salaryOf(employee)?.status != SalaryStatus.approved &&
                        _salaryOf(employee)?.status != SalaryStatus.pendingApproval)
                      TextButton(
                        onPressed: () => _request(employee),
                        child: Text(accountingText(context, 'sal_request_finance')),
                      ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}
