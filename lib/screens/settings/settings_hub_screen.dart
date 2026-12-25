import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/database/app_database.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/cloud_strings.dart';
import '../../l10n/platform_strings.dart';
import '../../l10n/feature_strings.dart';
import '../../l10n/settings_hub_strings.dart';
import '../../l10n/update_strings.dart';
import '../../services/backup/backup_service.dart';
import '../../state/app_events.dart';
import '../../state/auth_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_page.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/section_header.dart';
import '../audit_log_screen.dart';
import '../backup_center_screen.dart';
import '../cloud_account_screen.dart';
import '../data_overview_screen.dart';
import '../erp_settings_screen.dart';
import '../extras/app_lock_settings_screen.dart';
import '../extras/license_alerts_screen.dart';
import '../server_connection_screen.dart';
import '../licensing/plan_license_screen.dart';
import '../login_screen.dart';
import '../notifications_screen.dart';
import '../public_backup_screen.dart';
import '../system_settings_screen.dart';
import '../tools_screen.dart';
import '../tenant_subscription_screen.dart';
import '../update_screen.dart';
import '../user_management_screen.dart';
import 'about_app_screen.dart';
import 'store_profile_screen.dart';

/// شاشة الإعدادات الشاملة: كل الإعدادات والأقسام مجمعة في مجموعات واضحة.
class SettingsHubScreen extends StatelessWidget {
  const SettingsHubScreen({super.key});

  static const List<String> _extraTables = <String>[
    'postdated_cheques',
    'customer_installments',
    'customer_groups',
    'campaign_messages',
    'stocktakes',
    'stocktake_items',
    'staff_shifts',
    'supplier_quotes',
    'supplier_returns',
    'license_alerts',
    'report_definitions',
    'custom_reminders',
    'notification_history',
  ];

  Future<void> _eraseAllData(BuildContext context) async {
    final strings = context.s;
    final confirmed = await showConfirmDialog(
      context,
      title: hubText(strings, 'sh_erase_confirm_title'),
      message: hubText(strings, 'sh_erase_confirm'),
      confirmLabel: strings.t('delete'),
      cancelLabel: strings.t('cancel'),
      danger: true,
    );
    if (!confirmed || !context.mounted) return;
    final db = context.read<AppDatabase>().db;
    try {
      for (final table in <String>[...BackupService.tables, ..._extraTables]) {
        try {
          await db.delete(table);
        } catch (_) {}
      }
      AppEvents.instance.notifyDataChanged('settings');
      if (context.mounted) {
        showAppSnackBar(context, hubText(strings, 'sh_erased'), type: AppSnackType.success);
      }
    } catch (error) {
      if (context.mounted) {
        showAppSnackBar(context, '$error', type: AppSnackType.error);
      }
    }
  }

  Future<void> _logout(BuildContext context) async {
    final strings = context.s;
    final confirmed = await showConfirmDialog(
      context,
      title: strings.t('logout_confirm_title'),
      message: strings.t('logout_confirm_body'),
      confirmLabel: strings.t('logout'),
      cancelLabel: strings.t('cancel'),
      danger: true,
    );
    if (!confirmed || !context.mounted) return;
    await context.read<AuthState>().logout();
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool danger = false,
    Color? tintColor,
  }) {
    final colors = AppColors.of(context);
    final tint = danger ? colors.danger : (tintColor ?? colors.info);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        onTap: onTap,
        child: Row(
          children: <Widget>[
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: Icon(icon, color: tint, size: 21),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: danger ? colors.danger : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_left, color: colors.muted),
          ],
        ),
      ),
    );
  }

  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  /// شاشة قسم مبنية كجسم فقط (تُستخدم داخل الرئيسية) تُلف هنا بصفحة مستقلة بشريط عنوان.
  void _pushSection(BuildContext context, String title, Widget screen) {
    _push(context, AppPage(title: title, body: screen));
  }

  Widget _section(BuildContext context, String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.xs),
      child: SectionHeader(title: title, icon: icon),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    // الإعدادات بس هنا: كل شاشات الشغل اليومي في القائمة الجانبية مرة واحدة.
    return ListView(
      padding: AppSpacing.pagePadding,
      children: <Widget>[
        _section(context, hubText(strings, 'sh_section_store'), Icons.storefront_outlined),
        _tile(
          context,
          icon: Icons.storefront_outlined,
          title: hubText(strings, 'sh_store_profile'),
          subtitle: hubText(strings, 'sh_store_profile_sub'),
          onTap: () => _push(context, const StoreProfileScreen()),
        ),
        _tile(
          context,
          icon: Icons.tune,
          title: hubText(strings, 'sh_general'),
          subtitle: platformText(strings, 'sh_general_sub2'),
          onTap: () => _pushSection(context, strings.t('settings_general'), const SystemSettingsScreen()),
        ),
        _tile(
          context,
          icon: Icons.notifications_active_outlined,
          title: hubText(strings, 'sh_notifications'),
          subtitle: hubText(strings, 'sh_notifications_sub'),
          onTap: () => _push(context, const NotificationsScreen(initialTab: 2)),
        ),
        _section(context, platformText(strings, 'sh_section_account'), Icons.workspace_premium_outlined),
        _tile(
          context,
          icon: Icons.workspace_premium_outlined,
          title: hubText(strings, 'sh_subscription'),
          subtitle: hubText(strings, 'sh_subscription_sub'),
          onTap: () => _pushSection(
            context,
            hubText(strings, 'sh_subscription'),
            const TenantSubscriptionScreen(),
          ),
        ),
        _tile(
          context,
          icon: Icons.verified_outlined,
          title: featureText(strings, 'license_title'),
          subtitle: featureText(strings, 'license_tier_basic_desc'),
          onTap: () => _push(context, const PlanLicenseScreen()),
        ),
        _tile(
          context,
          icon: Icons.warning_amber_outlined,
          title: strings.t('nav_license_alerts'),
          subtitle: platformText(strings, 'sh_license_alerts_sub'),
          onTap: () => _push(context, const LicenseAlertsScreen()),
        ),
        _section(context, platformText(strings, 'sh_section_security'), Icons.shield_outlined),
        _tile(
          context,
          icon: Icons.manage_accounts_outlined,
          title: hubText(strings, 'sh_users'),
          subtitle: platformText(strings, 'sh_users_sub2'),
          onTap: () => _pushSection(context, hubText(strings, 'sh_users'), const UserManagementScreen()),
        ),
        _tile(
          context,
          icon: Icons.fact_check_outlined,
          title: hubText(strings, 'sh_audit'),
          subtitle: hubText(strings, 'sh_audit_sub'),
          onTap: () => _pushSection(context, hubText(strings, 'sh_audit'), const AuditLogScreen()),
        ),
        _tile(
          context,
          icon: Icons.lock_outline,
          title: hubText(strings, 'sh_privacy'),
          subtitle: hubText(strings, 'sh_privacy_sub'),
          onTap: () => _push(context, const AppLockSettingsScreen()),
        ),
        _section(context, platformText(strings, 'sh_section_data'), Icons.storage_outlined),
        _tile(
          context,
          icon: Icons.backup_outlined,
          title: hubText(strings, 'sh_backup'),
          subtitle: hubText(strings, 'sh_backup_sub'),
          onTap: () => _pushSection(context, hubText(strings, 'sh_backup'), const BackupCenterScreen()),
        ),
        _tile(
          context,
          icon: Icons.folder_shared_outlined,
          title: featureText(strings, 'backup_public_title'),
          subtitle: featureText(strings, 'backup_public_desc'),
          onTap: () => _push(context, const PublicBackupScreen()),
        ),
        _tile(
          context,
          icon: Icons.file_download_outlined,
          title: platformText(strings, 'sh_export'),
          subtitle: platformText(strings, 'sh_export_sub'),
          onTap: () => _pushSection(context, platformText(strings, 'sh_export'), const ToolsScreen()),
        ),
        _tile(
          context,
          icon: Icons.storage_outlined,
          title: hubText(strings, 'sh_data'),
          subtitle: hubText(strings, 'sh_data_sub'),
          onTap: () => _pushSection(context, hubText(strings, 'sh_data'), const DataOverviewScreen()),
        ),
        _section(context, platformText(strings, 'sh_section_connections'), Icons.hub_outlined),
        _tile(
          context,
          icon: Icons.cloud_outlined,
          title: cloudText(strings, 'cloud_title'),
          subtitle: cloudText(strings, 'cloud_menu_sub'),
          onTap: () => _push(context, const CloudAccountScreen()),
        ),
        _tile(
          context,
          icon: Icons.cloud_sync_outlined,
          title: platformText(strings, 'conn_title'),
          subtitle: platformText(strings, 'conn_network_moved'),
          onTap: () => _push(context, const ServerConnectionScreen()),
        ),
        _tile(
          context,
          icon: Icons.extension_outlined,
          title: platformText(strings, 'sh_integrations'),
          subtitle: platformText(strings, 'sh_integrations_sub'),
          onTap: () => _push(context, const ErpSettingsScreen()),
        ),
        _section(context, platformText(strings, 'sh_section_app'), Icons.info_outline),
        _tile(
          context,
          icon: Icons.system_update_alt,
          title: updateText(strings, 'update_title'),
          subtitle: updateText(strings, 'update_desc'),
          onTap: () => _push(context, const UpdateScreen()),
        ),
        _tile(
          context,
          icon: Icons.info_outline,
          title: hubText(strings, 'sh_about'),
          subtitle: hubText(strings, 'sh_about_sub'),
          onTap: () => _push(context, const AboutAppScreen()),
        ),
        _tile(
          context,
          icon: Icons.logout,
          title: strings.t('nav_logout'),
          subtitle: strings.t('settings_logout_hint'),
          danger: true,
          onTap: () => _logout(context),
        ),
        _tile(
          context,
          icon: Icons.delete_forever_outlined,
          title: hubText(strings, 'sh_erase'),
          subtitle: hubText(strings, 'sh_erase_sub'),
          danger: true,
          onTap: () => _eraseAllData(context),
        ),
        const SizedBox(height: AppSpacing.xxl),
      ],
    );
  }
}
