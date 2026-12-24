import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../l10n/feature_strings.dart';
import '../l10n/saas_strings.dart';
import '../services/backup/backup_service.dart';
import '../services/backup/public_backup_channel.dart';
import '../services/backup/public_backup_service.dart';
import '../state/branch_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_page.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/primary_button.dart';
import '../widgets/secondary_button.dart';
import '../widgets/section_header.dart';

/// شاشة النسخ الاحتياطي خارج مساحة التطبيق (مجلد التنزيلات): إنشاء نسخة الآن،
/// قائمة النسخ بالتواريخ والأحجام، استعادة أو حذف، واستعادة من ملف خارجي، وتشفير اختياري بـ PIN.
class PublicBackupScreen extends StatefulWidget {
  const PublicBackupScreen({super.key});

  @override
  State<PublicBackupScreen> createState() => _PublicBackupScreenState();
}

class _PublicBackupScreenState extends State<PublicBackupScreen> {
  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _keepController = TextEditingController(text: '10');
  bool _loading = true;
  bool _busy = false;
  bool _auto = true;
  List<PublicBackupFile> _files = <PublicBackupFile>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pinController.dispose();
    _keepController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final service = context.read<PublicBackupService>();
      final files = await service.list();
      final pin = await service.loadPin();
      final auto = await service.autoEnabled();
      final keep = await service.keepCount();
      if (!mounted) return;
      setState(() {
        _files = files;
        if (_pinController.text.isEmpty) _pinController.text = pin;
        _auto = auto;
        _keepController.text = '$keep';
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveSettings() async {
    final strings = context.s;
    final keep = int.tryParse(_keepController.text.trim()) ?? PublicBackupService.defaultKeep;
    await context.read<PublicBackupService>().saveSettings(
          auto: _auto,
          keep: keep,
          pin: _pinController.text.trim(),
        );
    if (!mounted) return;
    showAppSnackBar(context, featureText(strings, 'backup_public_settings_saved'), type: AppSnackType.success);
    await _load();
  }

  Future<void> _backupNow() async {
    final strings = context.s;
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final service = context.read<PublicBackupService>();
      final file = await service.saveNow(
        backupService: context.read<BackupService>(),
        pin: _pinController.text.trim(),
      );
      if (!mounted) return;
      showAppSnackBar(
        context,
        featureFormat(strings, 'backup_public_saved', <String, Object>{'path': file.path}),
        type: AppSnackType.success,
      );
      await _load();
    } catch (error) {
      if (mounted) {
        final message = '$error'.contains('PERMISSION_REQUIRED')
            ? featureText(strings, 'backup_permission_needed')
            : featureText(strings, 'backup_storage_unavailable');
        showAppSnackBar(context, message, type: AppSnackType.error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askPin() async {
    final strings = context.s;
    final controller = TextEditingController();
    final pin = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(featureText(strings, 'backup_public_pin_required')),
        content: TextField(
          controller: controller,
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: featureText(strings, 'backup_public_pin_label')),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(strings.t('cancel'))),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: Text(strings.t('ok')),
          ),
        ],
      ),
    );
    return (pin == null || pin.isEmpty) ? null : pin;
  }

  Future<void> _restore(PublicBackupFile file) async {
    final strings = context.s;
    final publicService = context.read<PublicBackupService>();
    String? pin = _pinController.text.trim().isEmpty ? null : _pinController.text.trim();
    String content;
    try {
      content = await publicService.read(file, pin: pin);
    } on FormatException catch (error) {
      if (error.message != 'BACKUP_PIN_REQUIRED' && error.message != 'BACKUP_BAD_PIN') {
        if (mounted) {
          showAppSnackBar(context, saasText(strings, 'backup_restore_invalid'), type: AppSnackType.error);
        }
        return;
      }
      if (!mounted) return;
      pin = await _askPin();
      if (pin == null) return;
      try {
        content = await publicService.read(file, pin: pin);
      } catch (_) {
        if (mounted) {
          showAppSnackBar(context, featureText(strings, 'backup_public_pin_wrong'), type: AppSnackType.error);
        }
        return;
      }
    } catch (_) {
      if (mounted) {
        showAppSnackBar(context, saasText(strings, 'backup_restore_invalid'), type: AppSnackType.error);
      }
      return;
    }
    await _confirmAndImport(content);
  }

  Future<void> _restoreFromFile() async {
    final strings = context.s;
    if (_busy) return;
    setState(() => _busy = true);
    String? content;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: <String>['json'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final picked = result.files.first;
      final bytes = picked.bytes;
      if (bytes != null) {
        content = utf8.decode(bytes);
      } else if (picked.path != null && picked.path!.isNotEmpty) {
        content = await File(picked.path!).readAsString();
      }
    } catch (_) {
      content = null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (content == null) {
      if (mounted) {
        showAppSnackBar(context, saasText(strings, 'backup_restore_invalid'), type: AppSnackType.error);
      }
      return;
    }
    final publicService = context.read<PublicBackupService>();
    final pin = _pinController.text.trim();
    String decoded;
    try {
      decoded = publicService.decodeContent(content, pin: pin);
    } on FormatException catch (error) {
      if (error.message != 'BACKUP_PIN_REQUIRED' && error.message != 'BACKUP_BAD_PIN') {
        if (mounted) {
          showAppSnackBar(context, saasText(strings, 'backup_restore_invalid'), type: AppSnackType.error);
        }
        return;
      }
      if (!mounted) return;
      final asked = await _askPin();
      if (asked == null) return;
      try {
        decoded = publicService.decodeContent(content, pin: asked);
      } catch (_) {
        if (mounted) {
          showAppSnackBar(context, featureText(strings, 'backup_public_pin_wrong'), type: AppSnackType.error);
        }
        return;
      }
    } catch (_) {
      if (mounted) {
        showAppSnackBar(context, saasText(strings, 'backup_restore_invalid'), type: AppSnackType.error);
      }
      return;
    }
    await _confirmAndImport(decoded);
  }

  Future<void> _confirmAndImport(String content) async {
    final strings = context.s;
    if (!mounted) return;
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
      await context.read<BackupService>().importFromJson(content);
      if (!mounted) return;
      showAppSnackBar(context, saasText(strings, 'backup_restored'), type: AppSnackType.success);
      try {
        await context.read<BranchState>().load();
      } catch (_) {}
      await _load();
    } catch (_) {
      if (mounted) {
        showAppSnackBar(context, saasText(strings, 'backup_restore_invalid'), type: AppSnackType.error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(PublicBackupFile file) async {
    final strings = context.s;
    final confirmed = await showConfirmDialog(
      context,
      title: featureText(strings, 'backup_public_delete'),
      message: file.name,
      confirmLabel: featureText(strings, 'backup_public_delete'),
      cancelLabel: strings.t('cancel'),
      danger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await context.read<PublicBackupService>().delete(file);
      if (!mounted) return;
      showAppSnackBar(context, featureText(strings, 'backup_public_deleted'), type: AppSnackType.success);
      await _load();
    } catch (_) {
      if (mounted) {
        showAppSnackBar(context, featureText(strings, 'backup_storage_unavailable'), type: AppSnackType.error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    return AppPage(
      title: featureText(strings, 'backup_public_title'),
      body: ListView(
        padding: AppSpacing.pagePadding,
        children: <Widget>[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(featureText(strings, 'backup_public_desc'), style: TextStyle(color: colors.muted)),
                const SizedBox(height: AppSpacing.md),
                AppPrimaryButton(
                  label: featureText(strings, 'backup_public_save_now'),
                  icon: Icons.save_alt_outlined,
                  loading: _busy,
                  expanded: true,
                  onPressed: _busy ? null : _backupNow,
                ),
                const SizedBox(height: AppSpacing.sm),
                AppSecondaryButton(
                  label: featureText(strings, 'backup_public_restore_from_file'),
                  icon: Icons.upload_file_outlined,
                  expanded: true,
                  onPressed: _busy ? null : _restoreFromFile,
                ),
                const SizedBox(height: AppSpacing.md),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _auto,
                  onChanged: (value) => setState(() => _auto = value),
                  title: Text(featureText(strings, 'backup_public_auto')),
                ),
                Row(
                  children: <Widget>[
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _pinController,
                        obscureText: true,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: featureText(strings, 'backup_public_pin_label')),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: TextField(
                        controller: _keepController,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: featureText(strings, 'backup_public_keep')),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                AppSecondaryButton(
                  label: strings.t('save'),
                  icon: Icons.save_outlined,
                  expanded: true,
                  onPressed: _busy ? null : _saveSettings,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          SectionHeader(
            title: featureText(strings, 'backup_public_title'),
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
                    ? Text(featureText(strings, 'backup_public_empty'), style: TextStyle(color: colors.muted))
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
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  TextButton(
                                    onPressed: _busy ? null : () => _restore(file),
                                    child: Text(featureText(strings, 'backup_public_restore')),
                                  ),
                                  IconButton(
                                    tooltip: featureText(strings, 'backup_public_delete'),
                                    icon: Icon(Icons.delete_outline, color: colors.danger, size: 20),
                                    onPressed: _busy ? null : () => _delete(file),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }
}
