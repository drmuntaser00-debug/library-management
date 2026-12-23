import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/branch_repository.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../state/branch_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/app_text_field.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/loading_state.dart';
import '../widgets/primary_button.dart';
import '../widgets/status_badge.dart';

class BranchesScreen extends StatefulWidget {
  const BranchesScreen({super.key});

  @override
  State<BranchesScreen> createState() => _BranchesScreenState();
}

class _BranchesScreenState extends State<BranchesScreen> {
  bool _loading = true;
  List<Branch> _branches = <Branch>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final branches = await context.read<BranchRepository>().list();
      if (!mounted) return;
      setState(() {
        _branches = branches;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openEditor([Branch? branch]) async {
    final strings = context.s;
    final nameController = TextEditingController(text: branch?.name ?? '');
    final codeController = TextEditingController(text: branch?.code ?? '');
    final addressController = TextEditingController(text: branch?.address ?? '');
    final phoneController = TextEditingController(text: branch?.phone ?? '');
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.t(branch == null ? 'add_branch' : 'edit_branch')),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  AppTextField(
                    controller: nameController,
                    label: strings.t('branch_name'),
                    icon: Icons.store_mall_directory_outlined,
                    validator: (v) => (v == null || v.trim().isEmpty) ? strings.t('required_field') : null,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(controller: codeController, label: strings.t('branch_code'), icon: Icons.tag),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(controller: addressController, label: strings.t('branch_address'), icon: Icons.location_on_outlined),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(controller: phoneController, label: strings.t('branch_phone'), icon: Icons.phone_outlined, keyboardType: TextInputType.phone),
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
    );
    if (saved != true || !mounted) return;
    try {
      final repo = context.read<BranchRepository>();
      if (branch == null) {
        await repo.create(
          name: nameController.text.trim(),
          code: codeController.text.trim().isEmpty ? null : codeController.text.trim(),
          address: addressController.text.trim().isEmpty ? null : addressController.text.trim(),
          phone: phoneController.text.trim().isEmpty ? null : phoneController.text.trim(),
        );
      } else {
        await repo.update(
          branch.copyWith(
            name: nameController.text.trim(),
            code: codeController.text.trim(),
            address: addressController.text.trim(),
            phone: phoneController.text.trim(),
          ),
        );
      }
      if (!mounted) return;
      showAppSnackBar(context, strings.t('branch_saved'), type: AppSnackType.success);
      await context.read<BranchState>().load();
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _delete(Branch branch) async {
    final strings = context.s;
    final confirmed = await showConfirmDialog(
      context,
      title: strings.t('delete'),
      message: strings.f('delete_branch_confirm', <String, Object>{'name': branch.name}),
      confirmLabel: strings.t('delete'),
      cancelLabel: strings.t('cancel'),
      danger: true,
    );
    if (!confirmed || !mounted) return;
    await context.read<BranchRepository>().softDelete(branch.id!);
    if (!mounted) return;
    await context.read<BranchState>().load();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final branchState = context.watch<BranchState>();
    return Column(
      children: <Widget>[
        Padding(
          padding: AppSpacing.pagePadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(strings.t('branches_title'),
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  ),
                  AppPrimaryButton(label: strings.t('add_branch'), icon: Icons.add, onPressed: () => _openEditor()),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(strings.t('branches_desc'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.muted)),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? LoadingState(message: strings.t('loading'))
              : _branches.isEmpty
                  ? EmptyState(icon: Icons.store_mall_directory_outlined, title: strings.t('no_branches'))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      itemCount: _branches.length,
                      itemBuilder: (context, index) {
                        final branch = _branches[index];
                        final isCurrent = branch.id == branchState.currentBranchId;
                        return AppCard(
                          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                          padding: const EdgeInsets.all(AppSpacing.md),
                          onTap: () => _openEditor(branch),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(branch.name,
                                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                                    Text(
                                      <String>[
                                        if ((branch.code ?? '').isNotEmpty) branch.code!,
                                        if ((branch.address ?? '').isNotEmpty) branch.address!,
                                        if ((branch.phone ?? '').isNotEmpty) branch.phone!,
                                      ].join(' • '),
                                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.muted),
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: <Widget>[
                                        StatusBadge(
                                          label: strings.t(branch.isActive ? 'branch_active' : 'branch_inactive'),
                                          color: branch.isActive ? colors.success : colors.muted,
                                        ),
                                        if (isCurrent) ...<Widget>[
                                          const SizedBox(width: 6),
                                          StatusBadge(label: strings.t('current_branch'), color: colors.info),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              if (!isCurrent)
                                IconButton(
                                  tooltip: strings.t('set_as_current'),
                                  icon: const Icon(Icons.check_circle_outline),
                                  onPressed: () => branchState.select(branch.id),
                                ),
                              IconButton(
                                icon: Icon(Icons.delete_outline, color: colors.danger),
                                onPressed: () => _delete(branch),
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
