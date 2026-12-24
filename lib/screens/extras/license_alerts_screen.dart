import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/license_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/extras_v5_strings.dart';
import '../../models/license_alert.dart';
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

/// تنبيهات انتهاء التراخيص والعقود مع مرفق لكل تنبيه.
class LicenseAlertsScreen extends StatefulWidget {
  const LicenseAlertsScreen({super.key});

  @override
  State<LicenseAlertsScreen> createState() => _LicenseAlertsScreenState();
}

class _LicenseAlertsScreenState extends State<LicenseAlertsScreen> {
  late final LicenseRepository _repo;
  List<LicenseAlert> _alerts = <LicenseAlert>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _repo = LicenseRepository(context.read<AppDatabase>());
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final list = await _repo.listAlerts();
      if (!mounted) return;
      setState(() {
        _alerts = list;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openEditor([LicenseAlert? alert]) async {
    final strings = context.s;
    final titleController = TextEditingController(text: alert?.title ?? '');
    final daysController = TextEditingController(text: '${alert?.remindDays ?? 30}');
    final attachmentController = TextEditingController(text: alert?.attachmentPath ?? '');
    final notesController = TextEditingController(text: alert?.notes ?? '');
    var kind = alert?.kind ?? 'license';
    var expiresAt = alert?.expiresAt ?? DateTime.now().add(const Duration(days: 365));
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(v5Text(strings, 'x5_add_license')),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  SegmentedButton<String>(
                    segments: <ButtonSegment<String>>[
                      ButtonSegment<String>(
                        value: 'license',
                        label: Text(v5Text(strings, 'x5_kind_license')),
                      ),
                      ButtonSegment<String>(
                        value: 'contract',
                        label: Text(v5Text(strings, 'x5_kind_contract')),
                      ),
                    ],
                    selected: <String>{kind},
                    onSelectionChanged: (values) => setDialogState(() => kind = values.first),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: titleController,
                    label: v5Text(strings, 'x5_title'),
                    icon: Icons.badge_outlined,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.event_outlined),
                    label: Text('${v5Text(strings, 'x5_expires_at')}: ${Formatters.date(expiresAt)}'),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: dialogContext,
                        initialDate: expiresAt,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                        helpText: v5Text(strings, 'x5_pick_date'),
                      );
                      if (picked != null) setDialogState(() => expiresAt = picked);
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: daysController,
                    label: v5Text(strings, 'x5_remind_days'),
                    icon: Icons.notifications_active_outlined,
                    keyboardType: TextInputType.number,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    controller: attachmentController,
                    label: v5Text(strings, 'x5_attachment'),
                    icon: Icons.attach_file,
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
            if (alert?.id != null)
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
    if (action == 'delete' && alert?.id != null) {
      final confirmed = await showConfirmDialog(
        context,
        title: strings.t('delete'),
        message: v5Text(strings, 'x5_delete_confirm'),
        confirmLabel: strings.t('delete'),
        cancelLabel: strings.t('cancel'),
        danger: true,
      );
      if (!confirmed) return;
      await _repo.deleteAlert(alert!.id!);
      await _load();
      return;
    }
    if (action != 'save') return;
    try {
      final entry = LicenseAlert(
        id: alert?.id,
        title: titleController.text.trim(),
        kind: kind,
        expiresAt: expiresAt,
        remindDays: int.tryParse(daysController.text.trim()) ?? 30,
        attachmentPath: attachmentController.text.trim().isEmpty ? null : attachmentController.text.trim(),
        notes: notesController.text.trim().isEmpty ? null : notesController.text.trim(),
        status: alert?.status ?? 'active',
        createdAt: alert?.createdAt ?? DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await _repo.saveAlert(entry);
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final attention = _alerts.where((a) => a.needsAttention).length;
    return AppPage(
      title: v5Text(strings, 'x5_licenses_title'),
      body: _loading
          ? const LoadingState()
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: <Widget>[
                SectionHeader(
                  title: v5Text(strings, 'x5_licenses_title'),
                  icon: Icons.verified_outlined,
                  actionLabel: v5Text(strings, 'x5_add_license'),
                  onAction: () => _openEditor(),
                ),
                if (attention > 0) ...<Widget>[
                  const SizedBox(height: AppSpacing.sm),
                  AppCard(
                    child: Row(
                      children: <Widget>[
                        Icon(Icons.warning_amber_outlined, color: colors.danger),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            v5Fmt(strings, 'x5_expiring_banner', <String, String>{
                              'count': '$attention',
                            }),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                if (_alerts.isEmpty)
                  EmptyState(
                    icon: Icons.verified_outlined,
                    title: v5Text(strings, 'x5_no_licenses'),
                    actionLabel: v5Text(strings, 'x5_add_license'),
                    onAction: () => _openEditor(),
                  )
                else
                  for (final alert in _alerts)
                    AppCard(
                      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                      onTap: () => _openEditor(alert),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  '${alert.title} • ${v5Text(strings, alert.kind == 'contract' ? 'x5_kind_contract' : 'x5_kind_license')}',
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${Formatters.date(alert.expiresAt)} • ${alert.isExpired ? v5Fmt(strings, 'x5_expired_ago', <String, String>{'days': '${alert.daysLeft.abs()}'}) : v5Fmt(strings, 'x5_days_left', <String, String>{'days': '${alert.daysLeft}'})}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                if (alert.attachmentPath != null && alert.attachmentPath!.isNotEmpty)
                                  Row(
                                    children: <Widget>[
                                      const Icon(Icons.attach_file, size: 14),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          alert.attachmentPath!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context).textTheme.bodySmall,
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                          if (alert.status == 'renewed')
                            StatusBadge(label: v5Text(strings, 'x5_renewed'), color: colors.success)
                          else
                            StatusBadge(
                              label: alert.isExpired
                                  ? v5Text(strings, 'x5_overdue')
                                  : alert.isDueSoon
                                      ? v5Text(strings, 'x5_due_soon')
                                      : v5Text(strings, 'x5_status'),
                              color: alert.isExpired
                                  ? colors.danger
                                  : alert.isDueSoon
                                      ? colors.warning
                                      : colors.muted,
                            ),
                          PopupMenuButton<String>(
                            tooltip: strings.t('actions'),
                            onSelected: (value) async {
                              if (alert.id != null) {
                                await _repo.setStatus(alert.id!, value);
                                await _load();
                              }
                            },
                            itemBuilder: (_) => <PopupMenuEntry<String>>[
                              PopupMenuItem<String>(
                                value: 'renewed',
                                child: Text(v5Text(strings, 'x5_renewed')),
                              ),
                              PopupMenuItem<String>(
                                value: 'active',
                                child: Text(strings.t('refresh')),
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
