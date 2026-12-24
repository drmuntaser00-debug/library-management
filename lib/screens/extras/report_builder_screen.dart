import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/report_builder_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/extras_v5_strings.dart';
import '../../models/report_definition.dart';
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

/// منشئ التقارير المخصصة: اختيار المصدر والأعمدة والتجميع والتواريخ ثم التشغيل والحفظ.
class ReportBuilderScreen extends StatefulWidget {
  const ReportBuilderScreen({super.key});

  @override
  State<ReportBuilderScreen> createState() => _ReportBuilderScreenState();
}

class _ReportBuilderScreenState extends State<ReportBuilderScreen> {
  late final ReportBuilderRepository _repo;
  List<ReportDefinition> _definitions = <ReportDefinition>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _repo = ReportBuilderRepository(context.read<AppDatabase>());
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final list = await _repo.listDefinitions();
      if (!mounted) return;
      setState(() {
        _definitions = list;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _sourceLabel(AppStrings strings, String source) {
    switch (source) {
      case 'products':
        return v5Text(strings, 'x5_source_products');
      case 'subscribers':
        return v5Text(strings, 'x5_source_subscribers');
      default:
        return v5Text(strings, 'x5_source_sales');
    }
  }

  String _groupLabelKey(String group) {
    switch (group) {
      case 'day':
        return 'x5_group_day';
      case 'month':
        return 'x5_group_month';
      case 'payment_method':
        return 'x5_group_payment';
      case 'category':
        return 'x5_group_category';
      case 'status':
        return 'x5_group_status';
      default:
        return 'x5_group_none';
    }
  }

  Future<void> _openBuilder([ReportDefinition? existing]) async {
    final strings = context.s;
    final nameController = TextEditingController(text: existing?.name ?? '');
    var source = existing?.source ?? 'sales';
    final selected = <String>{...?existing?.columns};
    var groupBy = existing?.groupBy ?? '';
    var dateFrom = existing?.dateFrom;
    var dateTo = existing?.dateTo;
    ReportDefinition? draft;
    final result = await showDialog<ReportDefinition>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final currentSource = reportSources[source]!;
          final groups = <String>['', ...currentSource.groupExpressions.keys];
          return AlertDialog(
            title: Text(v5Text(strings, 'x5_new_report')),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    AppTextField(
                      controller: nameController,
                      label: v5Text(strings, 'x5_report_name'),
                      icon: Icons.description_outlined,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    DropdownButtonFormField<String>(
                      value: source,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: v5Text(strings, 'x5_source')),
                      items: <DropdownMenuItem<String>>[
                        for (final key in reportSources.keys)
                          DropdownMenuItem<String>(
                            value: key,
                            child: Text(_sourceLabel(strings, key)),
                          ),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setDialogState(() {
                          source = value;
                          selected.clear();
                          groupBy = '';
                        });
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(v5Text(strings, 'x5_choose_columns'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    Wrap(
                      spacing: AppSpacing.sm,
                      children: <Widget>[
                        for (final entry in currentSource.columns.entries)
                          FilterChip(
                            label: Text(v5Text(strings, entry.value.labelKey)),
                            selected: selected.contains(entry.key),
                            onSelected: (value) => setDialogState(() {
                              if (value) {
                                selected.add(entry.key);
                              } else {
                                selected.remove(entry.key);
                              }
                            }),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    DropdownButtonFormField<String>(
                      value: groups.contains(groupBy) ? groupBy : '',
                      isExpanded: true,
                      decoration: InputDecoration(labelText: v5Text(strings, 'x5_group_by')),
                      items: <DropdownMenuItem<String>>[
                        for (final group in groups)
                          DropdownMenuItem<String>(
                            value: group,
                            child: Text(v5Text(strings, _groupLabelKey(group))),
                          ),
                      ],
                      onChanged: (value) => setDialogState(() => groupBy = value ?? ''),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: <Widget>[
                        OutlinedButton.icon(
                          icon: const Icon(Icons.event_outlined),
                          label: Text(
                            dateFrom == null
                                ? v5Text(strings, 'x5_from_date')
                                : '${v5Text(strings, 'x5_from_date')}: ${Formatters.date(dateFrom)}',
                          ),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: dialogContext,
                              initialDate: dateFrom ?? DateTime.now(),
                              firstDate: DateTime(2000),
                              lastDate: DateTime(2100),
                              helpText: v5Text(strings, 'x5_pick_date'),
                            );
                            if (picked != null) setDialogState(() => dateFrom = picked);
                          },
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.event_outlined),
                          label: Text(
                            dateTo == null
                                ? v5Text(strings, 'x5_to_date')
                                : '${v5Text(strings, 'x5_to_date')}: ${Formatters.date(dateTo)}',
                          ),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: dialogContext,
                              initialDate: dateTo ?? DateTime.now(),
                              firstDate: DateTime(2000),
                              lastDate: DateTime(2100),
                              helpText: v5Text(strings, 'x5_pick_date'),
                            );
                            if (picked != null) setDialogState(() => dateTo = picked);
                          },
                        ),
                        TextButton(
                          onPressed: () => setDialogState(() {
                            dateFrom = null;
                            dateTo = null;
                          }),
                          child: Text(v5Text(strings, 'x5_clear_dates')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(strings.t('cancel')),
              ),
              ElevatedButton(
                onPressed: () {
                  draft = ReportDefinition(
                    id: existing?.id,
                    name: nameController.text.trim(),
                    source: source,
                    columns: selected.toList(),
                    groupBy: groupBy.isEmpty ? null : groupBy,
                    dateFrom: dateFrom,
                    dateTo: dateTo,
                    createdAt: existing?.createdAt ?? DateTime.now(),
                    updatedAt: DateTime.now(),
                  );
                  Navigator.pop(dialogContext, draft);
                },
                child: Text(v5Text(strings, 'x5_run')),
              ),
            ],
          );
        },
      ),
    );
    if (result == null || !mounted) return;
    await _run(result);
  }

  Future<void> _run(ReportDefinition definition) async {
    final strings = context.s;
    try {
      final report = await _repo.run(definition);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(definition.name.isEmpty ? v5Text(strings, 'x5_report_builder_title') : definition.name),
          content: SizedBox(
            width: 560,
            height: 420,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  v5Fmt(strings, 'x5_rows_count', <String, String>{'count': '${report.rows.length}'}),
                  style: Theme.of(dialogContext).textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SingleChildScrollView(
                      child: DataTable(
                        columns: <DataColumn>[
                          for (final header in report.headers)
                            DataColumn(label: Text(v5Text(strings, header))),
                        ],
                        rows: <DataRow>[
                          for (final row in report.rows)
                            DataRow(
                              cells: <DataCell>[
                                for (final key in report.keys)
                                  DataCell(
                                    Text(
                                      row[key] == null
                                          ? '-'
                                          : row[key] is num
                                              ? Formatters.number(row[key] as num)
                                              : '${row[key]}',
                                    ),
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () async {
                try {
                  await _repo.saveDefinition(definition);
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                  await _load();
                } catch (error) {
                  if (dialogContext.mounted) {
                    showAppSnackBar(dialogContext, '$error', type: AppSnackType.error);
                  }
                }
              },
              child: Text(v5Text(strings, 'x5_save_report')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(strings.t('close')),
            ),
          ],
        ),
      );
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  Future<void> _delete(ReportDefinition definition) async {
    final strings = context.s;
    if (definition.id == null) return;
    final confirmed = await showConfirmDialog(
      context,
      title: strings.t('delete'),
      message: v5Text(strings, 'x5_delete_confirm'),
      confirmLabel: strings.t('delete'),
      cancelLabel: strings.t('cancel'),
      danger: true,
    );
    if (!confirmed) return;
    await _repo.deleteDefinition(definition.id!);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    return AppPage(
      title: v5Text(strings, 'x5_report_builder_title'),
      actions: <Widget>[
        IconButton(
          tooltip: v5Text(strings, 'x5_new_report'),
          icon: const Icon(Icons.add),
          onPressed: () => _openBuilder(),
        ),
      ],
      body: _loading
          ? const LoadingState()
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: <Widget>[
                SectionHeader(
                  title: v5Text(strings, 'x5_saved_reports'),
                  icon: Icons.table_chart_outlined,
                  actionLabel: v5Text(strings, 'x5_new_report'),
                  onAction: () => _openBuilder(),
                ),
                const SizedBox(height: AppSpacing.sm),
                if (_definitions.isEmpty)
                  EmptyState(
                    icon: Icons.table_chart_outlined,
                    title: v5Text(strings, 'x5_no_reports'),
                    actionLabel: v5Text(strings, 'x5_new_report'),
                    onAction: () => _openBuilder(),
                  )
                else
                  for (final definition in _definitions)
                    AppCard(
                      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                      onTap: () => _run(definition),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(definition.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                                const SizedBox(height: 2),
                                Text(
                                  '${_sourceLabel(strings, definition.source)} • ${definition.columns.length} ${v5Text(strings, 'x5_choose_columns')}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.edit_outlined),
                            tooltip: strings.t('edit'),
                            onPressed: () => _openBuilder(definition),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            tooltip: strings.t('delete'),
                            onPressed: () => _delete(definition),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
    );
  }
}
