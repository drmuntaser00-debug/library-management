import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/shift_repository.dart';
import '../../data/repositories/employee_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/extras_v5_strings.dart';
import '../../models/employee.dart';
import '../../models/staff_shift.dart';
import '../../state/branch_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_page.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/loading_state.dart';
import '../../widgets/section_header.dart';
import '../../widgets/status_badge.dart';

/// جدول ورديات الموظفين: إضافة/تعديل وردية مع منع التداخل وحساب الساعات.
class ShiftsScreen extends StatefulWidget {
  const ShiftsScreen({super.key});

  @override
  State<ShiftsScreen> createState() => _ShiftsScreenState();
}

class _ShiftsScreenState extends State<ShiftsScreen> {
  late final ShiftRepository _repo;
  List<StaffShift> _shifts = <StaffShift>[];
  List<Employee> _employees = <Employee>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _repo = ShiftRepository(context.read<AppDatabase>());
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final shifts = await _repo.list(branchId: branchId);
      var employees = <Employee>[];
      try {
        employees = await context.read<EmployeeRepository>().list();
      } catch (_) {
        employees = <Employee>[];
      }
      if (!mounted) return;
      setState(() {
        _shifts = shifts;
        _employees = employees.where((e) => e.isActive).toList();
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _statusLabel(AppStrings strings, String status) {
    switch (status) {
      case 'done':
        return v5Text(strings, 'x5_status_done');
      case 'absent':
        return v5Text(strings, 'x5_status_absent');
      case 'cancelled':
        return v5Text(strings, 'x5_status_cancelled');
      default:
        return v5Text(strings, 'x5_status_scheduled');
    }
  }

  Color _statusColor(AppColors colors, String status) {
    switch (status) {
      case 'done':
        return colors.success;
      case 'absent':
        return colors.danger;
      case 'cancelled':
        return colors.muted;
      default:
        return colors.info;
    }
  }

  Future<void> _openEditor([StaffShift? shift]) async {
    final strings = context.s;
    final branchId = context.read<BranchState>().currentBranchId;
    final nameController = TextEditingController(text: shift?.employeeName ?? '');
    final startController = TextEditingController(text: shift?.startTime ?? '09:00');
    final endController = TextEditingController(text: shift?.endTime ?? '17:00');
    final noteController = TextEditingController(text: shift?.roleNote ?? '');
    var date = shift?.shiftDate ?? DateTime.now();
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(v5Text(strings, shift == null ? 'x5_add_shift' : 'x5_shift_date')),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (_employees.isNotEmpty) ...<Widget>[
                    DropdownButtonFormField<String>(
                      value: _employees.any((e) => e.name == nameController.text)
                          ? nameController.text
                          : null,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: v5Text(strings, 'x5_employee')),
                      items: <DropdownMenuItem<String>>[
                        for (final employee in _employees)
                          DropdownMenuItem<String>(value: employee.name, child: Text(employee.name)),
                      ],
                      onChanged: (value) {
                        if (value != null) setDialogState(() => nameController.text = value);
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  AppTextField(
                    controller: nameController,
                    label: v5Text(strings, 'x5_employee'),
                    icon: Icons.badge_outlined,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.event_outlined),
                    label: Text('${v5Text(strings, 'x5_shift_date')}: ${Formatters.date(date)}'),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: dialogContext,
                        initialDate: date,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                        helpText: v5Text(strings, 'x5_pick_date'),
                      );
                      if (picked != null) setDialogState(() => date = picked);
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: AppTextField(
                          controller: startController,
                          label: v5Text(strings, 'x5_start_time'),
                          icon: Icons.schedule,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: AppTextField(
                          controller: endController,
                          label: v5Text(strings, 'x5_end_time'),
                          icon: Icons.timer_outlined,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: noteController,
                    label: strings.t('notes'),
                    icon: Icons.notes_outlined,
                  ),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            if (shift?.id != null)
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
    if (action == 'delete' && shift?.id != null) {
      final confirmed = await showConfirmDialog(
        context,
        title: strings.t('delete'),
        message: v5Text(strings, 'x5_delete_confirm'),
        confirmLabel: strings.t('delete'),
        cancelLabel: strings.t('cancel'),
        danger: true,
      );
      if (!confirmed) return;
      await _repo.delete(shift!.id!);
      await _load();
      return;
    }
    if (action != 'save') return;
    try {
      final entry = StaffShift(
        id: shift?.id,
        employeeId: shift?.employeeId,
        employeeName: nameController.text.trim(),
        shiftDate: date,
        startTime: startController.text.trim(),
        endTime: endController.text.trim(),
        roleNote: noteController.text.trim().isEmpty ? null : noteController.text.trim(),
        status: shift?.status ?? 'scheduled',
        branchId: branchId,
        createdAt: shift?.createdAt ?? DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await _repo.save(entry);
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _changeStatus(StaffShift shift, String status) async {
    if (shift.id == null) return;
    await _repo.setStatus(shift.id!, status);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final totalHours = _shifts
        .where((s) => s.status != 'cancelled')
        .fold<double>(0, (sum, s) => sum + s.hours);
    return AppPage(
      title: v5Text(strings, 'x5_shifts_title'),
      body: _loading
          ? const LoadingState()
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: <Widget>[
                SectionHeader(
                  title: v5Text(strings, 'x5_shifts_title'),
                  icon: Icons.event_available_outlined,
                  actionLabel: v5Text(strings, 'x5_add_shift'),
                  onAction: () => _openEditor(),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '${v5Text(strings, 'x5_week_total')}: ${totalHours.toStringAsFixed(1)} ${v5Text(strings, 'x5_hours')}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.md),
                if (_shifts.isEmpty)
                  EmptyState(
                    icon: Icons.event_available_outlined,
                    title: v5Text(strings, 'x5_no_shifts'),
                    actionLabel: v5Text(strings, 'x5_add_shift'),
                    onAction: () => _openEditor(),
                  )
                else
                  for (final shift in _shifts)
                    AppCard(
                      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                      onTap: () => _openEditor(shift),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(shift.employeeName, style: const TextStyle(fontWeight: FontWeight.w700)),
                                const SizedBox(height: 2),
                                Text(
                                  '${Formatters.date(shift.shiftDate)} • ${shift.startTime} - ${shift.endTime} • ${shift.hours.toStringAsFixed(1)} ${v5Text(strings, 'x5_hours')}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          StatusBadge(
                            label: _statusLabel(strings, shift.status),
                            color: _statusColor(colors, shift.status),
                          ),
                          PopupMenuButton<String>(
                            tooltip: strings.t('actions'),
                            onSelected: (value) => _changeStatus(shift, value),
                            itemBuilder: (_) => <PopupMenuEntry<String>>[
                              PopupMenuItem<String>(
                                value: 'scheduled',
                                child: Text(v5Text(strings, 'x5_status_scheduled')),
                              ),
                              PopupMenuItem<String>(
                                value: 'done',
                                child: Text(v5Text(strings, 'x5_status_done')),
                              ),
                              PopupMenuItem<String>(
                                value: 'absent',
                                child: Text(v5Text(strings, 'x5_status_absent')),
                              ),
                              PopupMenuItem<String>(
                                value: 'cancelled',
                                child: Text(v5Text(strings, 'x5_status_cancelled')),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
              ],
            ),
    );
  }
}
