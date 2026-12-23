import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../l10n/saas_strings.dart';
import '../services/backup/backup_service.dart';
import '../services/notifications/notification_center.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'app_snackbar.dart';

/// شريط تذكير هادئ أعلى الشاشة إذا مر أسبوع بدون نسخة احتياطية.
/// يمكن تأجيله، ويختفي فوراً بعد إنشاء نسخة.
class BackupReminderBanner extends StatefulWidget {
  const BackupReminderBanner({super.key});

  @override
  State<BackupReminderBanner> createState() => _BackupReminderBannerState();
}

class _BackupReminderBannerState extends State<BackupReminderBanner> {
  DateTime? _lastBackupAt;
  bool _loaded = false;
  bool _dismissed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final at = await context.read<BackupService>().lastBackupAt();
      if (!mounted) return;
      setState(() {
        _lastBackupAt = at;
        _loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  Future<void> _backupNow() async {
    final strings = context.s;
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final service = context.read<BackupService>();
      final json = await service.exportToJson();
      final path = await service.writeBackupFile(json);
      if (!mounted) return;
      setState(() => _lastBackupAt = DateTime.now());
      showAppSnackBar(
        context,
        saasFormat(strings, 'backup_done', <String, Object>{'path': path}),
        type: AppSnackType.success,
      );
    } catch (_) {
      if (mounted) showAppSnackBar(context, strings.t('error_generic'), type: AppSnackType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded || _dismissed) return const SizedBox.shrink();
    if (!backupIsOverdue(_lastBackupAt, DateTime.now())) return const SizedBox.shrink();
    final strings = context.s;
    final colors = AppColors.of(context);
    final desc = _lastBackupAt == null
        ? saasText(strings, 'backup_banner_never')
        : saasText(strings, 'backup_banner_desc');
    return Container(
      width: double.infinity,
      color: colors.warningSurface,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      child: Row(
        children: <Widget>[
          Icon(Icons.backup_outlined, size: 20, color: colors.warning),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              desc,
              style: TextStyle(color: colors.warning, fontSize: 12.5),
            ),
          ),
          TextButton(
            onPressed: _busy ? null : _backupNow,
            child: Text(saasText(strings, 'backup_now')),
          ),
          IconButton(
            tooltip: saasText(strings, 'backup_later'),
            icon: Icon(Icons.close, size: 18, color: colors.warning),
            onPressed: () => setState(() => _dismissed = true),
          ),
        ],
      ),
    );
  }
}
