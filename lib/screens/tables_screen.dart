import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../data/repositories/restaurant_table_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/lan_strings.dart';
import '../l10n/platform_strings.dart';
import '../models/models.dart';
import '../services/export/pdf_table_qr_sheet.dart';
import '../state/branch_state.dart';
import '../state/lan_server_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/app_text_field.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/loading_state.dart';
import '../widgets/primary_button.dart';
import '../widgets/secondary_button.dart';
import '../widgets/status_badge.dart';

/// إدارة طاولات المطعم/الكافيه: إضافة، تعديل، تبديل الحالة، حذف، وطباعة QR.
class TablesScreen extends StatefulWidget {
  const TablesScreen({super.key});

  @override
  State<TablesScreen> createState() => _TablesScreenState();
}

class _TablesScreenState extends State<TablesScreen> {
  bool _loading = true;
  List<RestaurantTable> _tables = <RestaurantTable>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final tables = await context.read<RestaurantTableRepository>().list(branchId: branchId);
      if (!mounted) return;
      setState(() {
        _tables = tables;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _statusLabel(AppStrings strings, String status) {
    switch (status) {
      case 'occupied':
        return strings.t('table_occupied');
      case 'reserved':
        return strings.t('table_reserved');
      default:
        return strings.t('table_free');
    }
  }

  Color _statusColor(AppColors colors, String status) {
    switch (status) {
      case 'occupied':
        return colors.danger;
      case 'reserved':
        return colors.warning;
      default:
        return colors.success;
    }
  }

  String _nextStatus(String status) {
    switch (status) {
      case 'free':
        return 'occupied';
      case 'occupied':
        return 'reserved';
      default:
        return 'free';
    }
  }

  Future<void> _cycleStatus(RestaurantTable table) async {
    if (table.id == null) return;
    final repo = context.read<RestaurantTableRepository>();
    await repo.setStatus(table.id!, _nextStatus(table.status));
    if (!mounted) return;
    await _load();
  }

  Future<void> _printQrSheet() async {
    final strings = context.s;
    final state = context.read<LanServerState>();
    if (!state.isRunning) {
      // منيو الطاولات بيشتغل من تطبيق «سيرفر الشبكة»، فالأكواد بتتطبع من هناك.
      showAppSnackBar(context, platformText(strings, 'tables_qr_in_server'), type: AppSnackType.info);
      return;
    }
    if (_tables.isEmpty) {
      showAppSnackBar(context, lanText(strings, 'lan_no_tables'), type: AppSnackType.warning);
      return;
    }
    final storeName = await context.read<SettingsRepository>().getString('app_name', fallback: strings.t('app_name'));
    final entries = <TableQrEntry>[];
    for (final table in _tables) {
      final url = state.menuUrl(tableId: table.id);
      if (url == null) continue;
      entries.add(TableQrEntry(title: table.displayName, url: url));
    }
    if (entries.isEmpty) {
      showAppSnackBar(context, lanText(strings, 'lan_no_tables'), type: AppSnackType.warning);
      return;
    }
    try {
      final bytes = await buildTableQrSheetPdf(
        strings: strings,
        storeName: storeName,
        entries: entries,
        wifiSsid: state.wifiSsid,
        wifiPassword: state.wifiPassword,
      );
      await Printing.layoutPdf(onLayout: (format) async => bytes);
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _openEditor([RestaurantTable? table]) async {
    final strings = context.s;
    final numberController = TextEditingController(text: table?.number ?? '');
    final nameController = TextEditingController(text: table?.name ?? '');
    final capacityController = TextEditingController(text: '${table?.capacity ?? 4}');
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.t(table == null ? 'add_table' : 'edit_table')),
        content: SizedBox(
          width: 380,
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                AppTextField(
                  controller: numberController,
                  label: strings.t('table_number'),
                  icon: Icons.table_restaurant_outlined,
                  validator: (value) =>
                      (value == null || value.trim().isEmpty) ? strings.t('table_required') : null,
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  controller: nameController,
                  label: strings.t('table_name'),
                  icon: Icons.label_outline,
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  controller: capacityController,
                  label: strings.t('table_capacity'),
                  icon: Icons.people_outline,
                  keyboardType: TextInputType.number,
                ),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(strings.t('cancel')),
          ),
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
      final repo = context.read<RestaurantTableRepository>();
      final branchId = context.read<BranchState>().currentBranchId;
      final capacity = int.tryParse(capacityController.text.trim()) ?? 4;
      if (table == null) {
        await repo.create(
          number: numberController.text.trim(),
          name: nameController.text.trim().isEmpty ? null : nameController.text.trim(),
          capacity: capacity,
          branchId: branchId,
        );
      } else {
        await repo.update(
          table.copyWith(
            number: numberController.text.trim(),
            name: nameController.text.trim().isEmpty ? null : nameController.text.trim(),
            capacity: capacity,
          ),
        );
      }
      if (!mounted) return;
      showAppSnackBar(context, strings.t('table_saved'), type: AppSnackType.success);
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _delete(RestaurantTable table) async {
    final strings = context.s;
    final confirmed = await showConfirmDialog(
      context,
      title: strings.t('delete'),
      message: strings.f('delete_table_confirm', <String, Object>{'number': table.number}),
      confirmLabel: strings.t('delete'),
      cancelLabel: strings.t('cancel'),
      danger: true,
    );
    if (!confirmed || !mounted || table.id == null) return;
    await context.read<RestaurantTableRepository>().softDelete(table.id!);
    if (!mounted) return;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    if (_loading) return LoadingState(message: strings.t('loading'));
    return Column(
      children: <Widget>[
        Padding(
          padding: AppSpacing.pagePadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                strings.t('tables_desc'),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.muted),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: <Widget>[
                  AppSecondaryButton(
                    label: lanText(strings, 'lan_print_tables_qr'),
                    icon: Icons.qr_code_2,
                    onPressed: _tables.isEmpty ? null : _printQrSheet,
                  ),
                  AppPrimaryButton(
                    label: strings.t('add_table'),
                    icon: Icons.add,
                    onPressed: () => _openEditor(),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: _tables.isEmpty
              ? EmptyState(
                  icon: Icons.table_restaurant_outlined,
                  title: strings.t('no_tables'),
                  message: strings.t('no_tables_desc'),
                  actionLabel: strings.t('add_table'),
                  actionIcon: Icons.add,
                  onAction: () => _openEditor(),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: _tables.length,
                  itemBuilder: (context, index) {
                    final table = _tables[index];
                    return AppCard(
                      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                      padding: const EdgeInsets.all(AppSpacing.md),
                      onTap: () => _openEditor(table),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  table.displayName,
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${strings.t('table_capacity')}: ${table.capacity}',
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.muted),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () => _cycleStatus(table),
                            child: StatusBadge(
                              label: _statusLabel(strings, table.status),
                              color: _statusColor(colors, table.status),
                            ),
                          ),
                          PopupMenuButton<String>(
                            onSelected: (action) {
                              switch (action) {
                                case 'edit':
                                  _openEditor(table);
                                  break;
                                case 'delete':
                                  _delete(table);
                                  break;
                              }
                            },
                            itemBuilder: (context) => <PopupMenuEntry<String>>[
                              PopupMenuItem<String>(value: 'edit', child: Text(strings.t('edit'))),
                              PopupMenuItem<String>(value: 'delete', child: Text(strings.t('delete'))),
                            ],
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
