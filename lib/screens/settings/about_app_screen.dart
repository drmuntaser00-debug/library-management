import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/database/app_database.dart';
import '../../data/database/database_schema.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/settings_hub_strings.dart';
import '../../l10n/update_strings.dart';
import '../../services/backup/backup_service.dart';
import '../../services/notifications/local_notification_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_page.dart';
import '../../widgets/section_header.dart';
import '../update_screen.dart';

/// شاشة حول التطبيق والتشخيص: الإصدار، إحصائيات القاعدة، حالة الإشعارات والنسخ.
class AboutAppScreen extends StatefulWidget {
  const AboutAppScreen({super.key});

  @override
  State<AboutAppScreen> createState() => _AboutAppScreenState();
}

class _AboutAppScreenState extends State<AboutAppScreen> {
  static const String appVersion = '2.3.0+5';
  static const String repoUrl = 'https://github.com/drmuntaser00-debug/library-management';

  bool _loading = true;
  int _products = 0;
  int _subscribers = 0;
  int _sales = 0;
  int _users = 0;
  DateTime? _lastBackup;
  bool _notificationsEnabled = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    final db = context.read<AppDatabase>();
    Future<int> count(String table) async {
      try {
        final rows = await db.db.rawQuery('SELECT COUNT(*) AS c FROM $table');
        final value = rows.isEmpty ? null : rows.first['c'];
        return value is int ? value : int.tryParse('$value') ?? 0;
      } catch (_) {
        return 0;
      }
    }

    final products = await count('products');
    final subscribers = await count('subscribers');
    final sales = await count('sales');
    final users = await count('users');
    DateTime? backup;
    try {
      backup = await BackupService(db).lastBackupAt();
    } catch (_) {
      backup = null;
    }
    var notifications = false;
    try {
      await LocalNotificationService.instance.init();
      notifications = await LocalNotificationService.instance.areNotificationsEnabled();
    } catch (_) {
      notifications = false;
    }
    if (!mounted) return;
    setState(() {
      _products = products;
      _subscribers = subscribers;
      _sales = sales;
      _users = users;
      _lastBackup = backup;
      _notificationsEnabled = notifications;
      _loading = false;
    });
  }

  String _diagnosticsText() {
    final buffer = StringBuffer()
      ..writeln('version: $appVersion')
      ..writeln('db_version: ${DatabaseSchema.version}')
      ..writeln('platform: ${Platform.operatingSystem}')
      ..writeln('products: $_products')
      ..writeln('subscribers: $_subscribers')
      ..writeln('sales: $_sales')
      ..writeln('users: $_users')
      ..writeln('notifications_enabled: $_notificationsEnabled')
      ..writeln('last_backup: ${_lastBackup?.toIso8601String() ?? '-'}');
    return buffer.toString();
  }

  Future<void> _copyDiagnostics() async {
    await Clipboard.setData(ClipboardData(text: _diagnosticsText()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(hubText(context.s, 'about_copied'))),
    );
  }

  Future<void> _openRepo() async {
    try {
      await launchUrl(Uri.parse(repoUrl), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  Future<void> _openUpdate() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const UpdateScreen()),
    );
  }

  Widget _row(BuildContext context, String label, String value) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(label)),
          Text(value, style: TextStyle(color: colors.muted, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final never = hubText(strings, 'about_never_backup');
    final lastBackup = _lastBackup == null
        ? never
        : '${_lastBackup!.year}-${_lastBackup!.month.toString().padLeft(2, '0')}-${_lastBackup!.day.toString().padLeft(2, '0')}';
    return AppPage(
      title: hubText(strings, 'about_title'),
      actions: <Widget>[
        IconButton(
          tooltip: hubText(strings, 'about_refresh'),
          icon: const Icon(Icons.refresh),
          onPressed: _load,
        ),
        IconButton(
          tooltip: hubText(strings, 'about_copied'),
          icon: const Icon(Icons.copy_all_outlined),
          onPressed: _copyDiagnostics,
        ),
      ],
      body: ListView(
        padding: AppSpacing.pagePadding,
        children: <Widget>[
          SectionHeader(title: hubText(strings, 'about_diag'), icon: Icons.info_outline),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Column(
              children: <Widget>[
                _row(context, hubText(strings, 'about_app_name'), strings.t('app_name')),
                _row(context, hubText(strings, 'about_version'), appVersion),
                _row(context, hubText(strings, 'about_db_version'), '${DatabaseSchema.version}'),
                _row(context, hubText(strings, 'about_system'), Platform.operatingSystem),
                _row(context, hubText(strings, 'about_notifications'),
                    hubText(strings, _notificationsEnabled ? 'about_notifications_on' : 'about_notifications_off')),
                _row(context, hubText(strings, 'about_last_backup'), lastBackup),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          SectionHeader(title: hubText(strings, 'sh_data'), icon: Icons.storage_outlined),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Column(
              children: <Widget>[
                _row(context, hubText(strings, 'about_products'), '$_products'),
                _row(context, hubText(strings, 'about_subscribers'), '$_subscribers'),
                _row(context, hubText(strings, 'about_sales'), '$_sales'),
                _row(context, hubText(strings, 'about_users'), '$_users'),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          SectionHeader(title: hubText(strings, 'about_links'), icon: Icons.link_outlined),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            onTap: _openUpdate,
            child: Row(
              children: <Widget>[
                Icon(Icons.system_update_alt, color: colors.info),
                const SizedBox(width: AppSpacing.md),
                Expanded(child: Text(updateText(strings, 'update_title'))),
                const Icon(Icons.chevron_left, size: 18),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            onTap: _openRepo,
            child: Row(
              children: <Widget>[
                Icon(Icons.code_outlined, color: colors.info),
                const SizedBox(width: AppSpacing.md),
                Expanded(child: Text(hubText(strings, 'about_source'))),
                const Icon(Icons.open_in_new, size: 18),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            hubText(strings, 'about_license'),
            style: TextStyle(color: colors.muted, fontSize: 12.5),
          ),
          if (_loading) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            LinearProgressIndicator(color: colors.info),
          ],
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }
}
