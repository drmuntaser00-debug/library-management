import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/branch_repository.dart';
import '../data/repositories/employee_repository.dart';
import '../domain/verticals/job_titles.dart';
import '../state/app_settings_state.dart';
import '../state/branch_state.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/app_text_field.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/loading_state.dart';
import '../widgets/primary_button.dart';
import '../widgets/stat_card.dart';
import '../widgets/status_badge.dart';
import '../l10n/ui_strings.dart';

class EmployeesScreen extends StatefulWidget {
  const EmployeesScreen({super.key});

  @override
  State<EmployeesScreen> createState() => _EmployeesScreenState();
}

class _EmployeesScreenState extends State<EmployeesScreen> {
  bool _loading = true;
  List<Employee> _employees = <Employee>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final list = await context.read<EmployeeRepository>().list();
      if (!mounted) return;
      setState(() {
        _employees = list;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openEditor([Employee? employee]) async {
    final strings = context.s;
    final nameController = TextEditingController(text: employee?.name ?? '');
    final emailController = TextEditingController(text: employee?.email ?? '');
    final phoneController = TextEditingController(text: employee?.phone ?? '');
    final positionController = TextEditingController(text: employee?.position ?? '');
    final salaryController = TextEditingController(text: (employee?.salary ?? 0).toStringAsFixed(2));
    final notesController = TextEditingController(text: employee?.notes ?? '');
    final usernameController = TextEditingController();
    final passwordController = TextEditingController();
    bool createLogin = false;
    final branches = await context.read<BranchRepository>().list();
    int? branchId = employee?.branchId ??
        context.read<BranchState>().currentBranchId ??
        (branches.isNotEmpty ? branches.first.id : null);
    if (branchId != null && !branches.any((b) => b.id == branchId)) {
      branchId = branches.isNotEmpty ? branches.first.id : null;
    }
    final businessId = context.read<AppSettingsState>().business.id;
    final languageCode = context.read<AppSettingsState>().languageCode;
    final presets = jobTitlePresetsFor(businessId);
    JobTitlePreset? selectedPreset;
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(strings.t(employee == null ? 'add_employee' : 'edit_employee')),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    AppTextField(
                      controller: nameController,
                      label: strings.t('employee_name'),
                      icon: Icons.person_outline,
                      validator: (v) => (v == null || v.trim().isEmpty) ? strings.t('required_field') : null,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(controller: positionController, label: strings.t('position'), icon: Icons.work_outline),
                    if (employee == null) ...<Widget>[
                      const SizedBox(height: AppSpacing.sm),
                      DropdownButtonFormField<String>(
                        value: selectedPreset?.id,
                        decoration: InputDecoration(
                          labelText: tr('emp_preset_title'),
                          prefixIcon: Icon(Icons.assignment_ind_outlined),
                        ),
                        items: <DropdownMenuItem<String>>[
                          for (final preset in presets)
                            DropdownMenuItem<String>(
                              value: preset.id,
                              child: Text(preset.title(languageCode)),
                            ),
                        ],
                        onChanged: (id) {
                          if (id == null) return;
                          JobTitlePreset? preset;
                          for (final item in presets) {
                            if (item.id == id) preset = item;
                          }
                          if (preset == null) return;
                          setDialogState(() {
                            selectedPreset = preset;
                            positionController.text = preset!.title(languageCode);
                          });
                        },
                      ),
                      if (selectedPreset != null) ...<Widget>[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          selectedPreset!.permissions(languageCode),
                          style: Theme.of(dialogContext).textTheme.bodySmall,
                        ),
                      ],
                    ],
                    if (branches.isNotEmpty) ...<Widget>[
                      const SizedBox(height: AppSpacing.md),
                      DropdownButtonFormField<int?>(
                        value: branchId,
                        decoration: InputDecoration(
                          labelText: strings.t('branch'),
                          prefixIcon: const Icon(Icons.store_mall_directory_outlined),
                        ),
                        items: <DropdownMenuItem<int?>>[
                          for (final branch in branches)
                            DropdownMenuItem<int?>(
                              value: branch.id,
                              child: Text(branch.name),
                            ),
                        ],
                        onChanged: (value) => setDialogState(() => branchId = value),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(controller: phoneController, label: strings.t('phone'), icon: Icons.phone_outlined, keyboardType: TextInputType.phone),
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(controller: emailController, label: strings.t('email_optional'), icon: Icons.email_outlined, keyboardType: TextInputType.emailAddress),
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(controller: salaryController, label: strings.t('salary'), icon: Icons.money_outlined, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(controller: notesController, label: strings.t('notes'), icon: Icons.notes_outlined, maxLines: 2),
                    if (employee == null) ...<Widget>[
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: createLogin,
                        onChanged: (value) => setDialogState(() => createLogin = value ?? false),
                        title: Text(strings.t('create_login')),
                      ),
                      if (createLogin) ...<Widget>[
                        AppTextField(controller: usernameController, label: strings.t('login_username'), icon: Icons.badge_outlined),
                        const SizedBox(height: AppSpacing.md),
                        AppTextField(controller: passwordController, label: strings.t('login_password'), icon: Icons.lock_outline, obscure: true),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(strings.t('cancel'))),
            ElevatedButton(
              onPressed: () {
                if (formKey.currentState!.validate()) Navigator.pop(dialogContext, true);
              },
              child: Text(strings.t('save')),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;
    try {
      final repo = context.read<EmployeeRepository>();
      if (employee == null) {
        await repo.addEmployee(
          name: nameController.text.trim(),
          email: emailController.text.trim().isEmpty ? null : emailController.text.trim(),
          phone: phoneController.text.trim().isEmpty ? null : phoneController.text.trim(),
          position: positionController.text.trim().isEmpty ? null : positionController.text.trim(),
          role: selectedPreset?.role.name,
          salary: double.tryParse(salaryController.text.trim()) ?? 0,
          notes: notesController.text.trim().isEmpty ? null : notesController.text.trim(),
          username: createLogin ? usernameController.text.trim() : null,
          password: createLogin ? passwordController.text : null,
          branchId: branchId,
        );
      } else {
        await repo.updateEmployee(
          employee.copyWith(
            name: nameController.text.trim(),
            email: emailController.text.trim(),
            phone: phoneController.text.trim(),
            position: positionController.text.trim(),
            salary: double.tryParse(salaryController.text.trim()) ?? employee.salary,
            notes: notesController.text.trim(),
            branchId: branchId,
          ),
        );
      }
      if (!mounted) return;
      showAppSnackBar(context, strings.t('employee_saved'), type: AppSnackType.success);
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _delete(Employee employee) async {
    final strings = context.s;
    final confirmed = await showConfirmDialog(
      context,
      title: strings.t('delete'),
      message: strings.f('delete_employee_confirm', <String, Object>{'name': employee.name}),
      confirmLabel: strings.t('delete'),
      cancelLabel: strings.t('cancel'),
      danger: true,
    );
    if (!confirmed || !mounted) return;
    await context.read<EmployeeRepository>().softDelete(employee.id!);
    if (!mounted) return;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final totalEmployees = _employees.length;
    final activeEmployees = _employees.where((e) => e.isActive).length;
    return Column(
      children: <Widget>[
        Padding(
          padding: AppSpacing.pagePadding,
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(strings.t('employees_title'),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              ),
              AppPrimaryButton(
                label: strings.t('add_employee'),
                icon: Icons.person_add_alt_1,
                onPressed: () => _openEditor(),
              ),
            ],
          ),
        ),
        if (!_loading && _employees.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: SizedBox(
              height: 112,
              child: StatCard(
                title: strings.t('kpi_employees'),
                value: '$totalEmployees',
                icon: Icons.groups_outlined,
                color: colors.info,
                subtitle: strings.f('kpi_employees_active', <String, Object>{'count': activeEmployees}),
              ),
            ),
          ),
        Expanded(
          child: _loading
              ? LoadingState(message: strings.t('loading'))
              : _employees.isEmpty
                  ? EmptyState(
                      icon: Icons.badge_outlined,
                      title: strings.t('no_employees'),
                      message: strings.t('no_employees_desc'),
                      actionLabel: strings.t('add_employee'),
                      actionIcon: Icons.add,
                      onAction: () => _openEditor(),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      itemCount: _employees.length,
                      itemBuilder: (context, index) {
                        final employee = _employees[index];
                        return AppCard(
                          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                          padding: const EdgeInsets.all(AppSpacing.md),
                          onTap: () => _openEditor(employee),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(employee.name,
                                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                                    Text(
                                      <String>[
                                        if ((employee.position ?? '').isNotEmpty) employee.position!,
                                        Formatters.money(employee.salary),
                                        if ((employee.phone ?? '').isNotEmpty) employee.phone!,
                                      ].join(' • '),
                                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.muted),
                                    ),
                                    const SizedBox(height: 6),
                                    StatusBadge(
                                      label: strings.t(employee.isActive ? 'employee_active' : 'employee_inactive'),
                                      color: employee.isActive ? colors.success : colors.muted,
                                    ),
                                  ],
                                ),
                              ),
                              Switch(
                                value: employee.isActive,
                                onChanged: (value) async {
                                  await context.read<EmployeeRepository>().toggleActive(employee.id!, value);
                                  await _load();
                                },
                              ),
                              IconButton(
                                icon: Icon(Icons.delete_outline, color: colors.danger),
                                onPressed: () => _delete(employee),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
