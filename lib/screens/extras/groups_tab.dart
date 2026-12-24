import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/customer_group_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/extras_v5_strings.dart';
import '../../models/customer_group.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/loading_state.dart';
import '../../widgets/section_header.dart';

/// تبويب مجموعات العملاء (وسوم) مع عدد الأعضاء ونسبة خصم لكل مجموعة.
class GroupsTab extends StatefulWidget {
  const GroupsTab({super.key});

  @override
  State<GroupsTab> createState() => _GroupsTabState();
}

class _GroupsTabState extends State<GroupsTab> {
  late final CustomerGroupRepository _repo;
  List<CustomerGroup> _groups = <CustomerGroup>[];
  Map<int, int> _counts = <int, int>{};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _repo = CustomerGroupRepository(context.read<AppDatabase>());
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final groups = await _repo.listGroups();
      final counts = await _repo.groupCounts();
      if (!mounted) return;
      setState(() {
        _groups = groups;
        _counts = counts;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openEditor([CustomerGroup? group]) async {
    final strings = context.s;
    final nameController = TextEditingController(text: group?.name ?? '');
    final discountController =
        TextEditingController(text: group == null ? '0' : group.discountPercent.toStringAsFixed(0));
    final notesController = TextEditingController(text: group?.notes ?? '');
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(v5Text(strings, group == null ? 'x5_add_group' : 'x5_edit_group')),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                AppTextField(
                  controller: nameController,
                  label: v5Text(strings, 'x5_group_name'),
                  icon: Icons.local_offer_outlined,
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  controller: discountController,
                  label: v5Text(strings, 'x5_discount_percent'),
                  icon: Icons.percent,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  controller: notesController,
                  label: strings.t('notes'),
                  icon: Icons.notes_outlined,
                  maxLines: 2,
                ),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          if (group?.id != null)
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
    );
    if (!mounted) return;
    if (action == 'delete' && group?.id != null) {
      final confirmed = await showConfirmDialog(
        context,
        title: strings.t('delete'),
        message: v5Text(strings, 'x5_delete_confirm'),
        confirmLabel: strings.t('delete'),
        cancelLabel: strings.t('cancel'),
        danger: true,
      );
      if (!confirmed) return;
      await _repo.deleteGroup(group!.id!);
      await _load();
      return;
    }
    if (action != 'save') return;
    try {
      final entry = CustomerGroup(
        id: group?.id,
        name: nameController.text.trim(),
        discountPercent: double.tryParse(discountController.text.trim()) ?? 0,
        notes: notesController.text.trim().isEmpty ? null : notesController.text.trim(),
        createdAt: group?.createdAt ?? DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await _repo.saveGroup(entry);
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _showMembers(CustomerGroup group) async {
    final strings = context.s;
    if (group.id == null) return;
    final members = await _repo.membersOf(group.id!);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${v5Text(strings, 'x5_members')} • ${group.name}'),
        content: SizedBox(
          width: 380,
          child: members.isEmpty
              ? Text(v5Text(strings, 'x5_no_groups'))
              : SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      for (final member in members)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.person_outline),
                          title: Text(member.name),
                          subtitle: Text(member.phone ?? v5Text(strings, 'x5_no_phone')),
                        ),
                    ],
                  ),
                ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(strings.t('close')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    if (_loading) return const LoadingState();
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: <Widget>[
        SectionHeader(
          title: v5Text(strings, 'x5_groups_tab'),
          icon: Icons.local_offer_outlined,
          actionLabel: v5Text(strings, 'x5_add_group'),
          onAction: () => _openEditor(),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (_groups.isEmpty)
          EmptyState(
            icon: Icons.local_offer_outlined,
            title: v5Text(strings, 'x5_no_groups'),
            actionLabel: v5Text(strings, 'x5_add_group'),
            onAction: () => _openEditor(),
          )
        else
          for (final group in _groups)
            AppCard(
              margin: const EdgeInsets.only(bottom: AppSpacing.sm),
              onTap: () => _openEditor(group),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(group.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(
                          '${v5Text(strings, 'x5_members')}: ${group.id == null ? 0 : (_counts[group.id] ?? 0)} • ${v5Text(strings, 'x5_discount_percent')}: ${group.discountPercent.toStringAsFixed(0)}%',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: v5Text(strings, 'x5_members'),
                    icon: const Icon(Icons.people_outline),
                    onPressed: () => _showMembers(group),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}
