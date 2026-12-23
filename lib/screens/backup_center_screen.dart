import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../l10n/saas_strings.dart';
import '../services/backup/backup_file_info.dart';
import '../services/backup/backup_service.dart';
import '../state/branch_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/primary_button.dart';
import '../widgets/secondary_button.dart';
import '../widgets/section_header.dart';

/// مركز النسخ الاحتياطي: إنشاء نسخة بضغطة واحدة، استعادة من ملف أو نص،
/// وقائمة النسخ المحفوظة على الجهاز.
class BackupCenterScreen extends StatefulWidget {
  const BackupCenterScreen({super.key});

  @override
  State<BackupCenterScreen> createState() => _BackupCenterScreenState();
}

class _BackupCenterScreenState extends State<BackupCenterScreen> {
  final TextEditingController _pasteController = TextEditingController();
  bool _loading = true;
  bool _busy = false;
  DateTime? _lastBackupAt;
  List<BackupFileInfo> _files = <BackupFileInfo>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pasteController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final service = context.read<BackupService>();
      final at = await service.lastBackupAt();
      final files = await service.listBackupFiles();
      if (!mounted) return;
      setState(() {
        _lastBackupAt = at;
        _files = files;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createBackup() async {
    final strings = context.s;
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final service = context.read<BackupService>();
      final json = await service.exportToJson();
      final path = await service.writeBackupFile(json);
      if (!mounted) return;
      showAppSnackBar(
        context,
        saasFormat(strings, 'backup_done', <String, Object>{'path': path}),
        type: AppSnackType.success,
      );
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyJson() async {
    final strings = context.s;
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final json = await context.read<BackupService>().exportToJson();
      await Clipboard.setData(ClipboardData(text: json));
      if (!mounted) return;
      showAppSnackBar(context, strings.t('copied'), type: AppSnackType.success);
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmAndRestore(Future<String> Function() reader) async {
    final strings = context.s;
    final confirmed = await showConfirmDialog(
      context,
      title: saasText(strings, 'backup_restore_confirm_title'),
      message: saasText(strings, 'backup_restore_confirm'),
      confirmLabel: saasText(strings, 'backup_restore'),
      cancelLabel: strings.t('cancel'),
      danger: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      final json = await reader();
      await context.read<BackupService>().importFromJson(json);
      if (!mounted) return;
      showAppSnackBar(context, saasText(strings, 'backup_restored'), type: AppSnackType.success);
      await context.read<BranchState>().load();
      _pasteController.clear();
      await _load();
    } catch (_) {
      if (mounted) {
        showAppSnackBar(context, saasText(strings, 'backup_restore_invalid'), type: AppSnackType.error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreFile(BackupFileInfo info) async {
    final service = context.read<BackupService>();
    await _confirmAndRestore(() => service.readBackupFile(info.path));
  }

  Future<void> _restorePasted() async {
    final text = _pasteController.text.trim();
    if (text.isEmpty) return;
    await _confirmAndRestore(() async => text);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final lastLabel = _lastBackupAt == null
        ? saasText(strings, 'backup_never')
        : saasFormat(
            strings,
            'backup_last',
            <String, Object>{'date': Formatters.dateTime(_lastBackupAt)},
          );
    return ListView(
      padding: AppSpacing.pagePadding,
      children: <Widget>[
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(Icons.backup_outlined, color: colors.info),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      lastLabel,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(saasText(strings, 'backup_desc'), style: TextStyle(color: colors.muted)),
              const SizedBox(height: AppSpacing.md),
              AppPrimaryButton(
                label: saasText(strings, 'backup_now'),
                icon: Icons.download_outlined,
                loading: _busy,
                expanded: true,
                onPressed: _createBackup,
              ),
              const SizedBox(height: AppSpacing.sm),
              AppSecondaryButton(
                label: saasText(strings, 'backup_copy_json'),
                icon: Icons.copy_all_outlined,
                expanded: true,
                onPressed: _busy ? null : _copyJson,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        SectionHeader(
          title: saasText(strings, 'backup_files_title'),
          icon: Icons.folder_copy_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.all(AppSpacing.md),
                  child: Center(child: CircularProgressIndicator()),
                )
              : _files.isEmpty
                  ? Text(saasText(strings, 'backup_no_files'), style: TextStyle(color: colors.muted))
                  : Column(
                      children: <Widget>[
                        for (final file in _files)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.description_outlined),
                            title: Text(file.name, style: const TextStyle(fontSize: 13)),
                            subtitle: Text(
                              '${Formatters.dateTime(file.modifiedAt)} • ${file.sizeLabel}',
                              style: TextStyle(fontSize: 11, color: colors.muted),
                            ),
                            trailing: TextButton(
                              onPressed: _busy ? null : () => _restoreFile(file),
                              child: Text(saasText(strings, 'backup_restore')),
                            ),
                          ),
                      ],
                    ),
        ),
        const SizedBox(height: AppSpacing.xl),
        SectionHeader(
          title: saasText(strings, 'backup_paste_title'),
          icon: Icons.content_paste_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                controller: _pasteController,
                maxLines: 4,
                decoration: InputDecoration(hintText: saasText(strings, 'backup_paste_hint')),
              ),
              const SizedBox(height: AppSpacing.md),
              AppSecondaryButton(
                label: saasText(strings, 'backup_restore'),
                icon: Icons.upload_outlined,
                expanded: true,
                onPressed: _busy ? null : _restorePasted,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),
      ],
    );
  }
}
