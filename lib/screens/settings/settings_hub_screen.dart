import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/database/app_database.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/feature_strings.dart';
import '../../l10n/settings_hub_strings.dart';
import '../../l10n/update_strings.dart';
import '../../services/backup/backup_service.dart';
import '../../state/app_events.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/section_header.dart';
import '../accounting/accounting_screen.dart';
import '../attendance_screen.dart';
import '../audit_log_screen.dart';
import '../backup_center_screen.dart';
import '../branches_screen.dart';
import '../data_overview_screen.dart';
import '../employees_screen.dart';
import '../erp_settings_screen.dart';
import '../extras/app_lock_settings_screen.dart';
import '../extras/extras_hub_screen.dart';
import '../hub_mode_screen.dart';
import '../licensing/plan_license_screen.dart';
import '../loyalty_screen.dart';
import '../notifications_screen.dart';
import '../public_backup_screen.dart';
import '../subscription_plans_screen.dart';
import '../system_settings_screen.dart';
import '../tables_screen.dart';
import '../tenant_subscription_screen.dart';
import '../update_screen.dart';
import '../user_management_screen.dart';
import 'about_app_screen.dart';
import 'store_profile_screen.dart';

/// شاشة الإعدادات الشاملة: كل إعدادات التطبيق مجمعة في أقسام مرتبة.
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

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required String titleKey,
    required String subtitleKey,
    required VoidCallback onTap,
    bool danger = false,
  }) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final tint = danger ? colors.danger : colors.info;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        onTap: onTap,
        child: Row(
          children: <Widget>[
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: tint.withOpacity(0.14),
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: Icon(icon, color: tint),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    hubText(strings, titleKey),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: danger ? colors.danger : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    hubText(strings, subtitleKey),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_left),
          ],
        ),
      ),
    );
  }

  Widget _featureTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        onTap: onTap,
        child: Row(
          children: <Widget>[
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: colors.info.withOpacity(0.14),
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: Icon(icon, color: colors.info),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: Theme.of(context).textTheme.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            const Icon(Icons.chevron_left),
          ],
        ),
      ),
    );
  }

  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    return ListView(
      padding: AppSpacing.pagePadding,
      children: <Widget>[
        SectionHeader(
          title: hubText(strings, 'sh_section_store'),
          icon: Icons.storefront_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        _tile(
          context,
          icon: Icons.store_mall_directory_outlined,
          titleKey: 'sh_store_profile',
          subtitleKey: 'sh_store_profile_sub',
          onTap: () => _push(context, const StoreProfileScreen()),
        ),
        _tile(
          context,
          icon: Icons.tune,
          titleKey: 'sh_general',
          subtitleKey: 'sh_general_sub',
          onTap: () => _push(context, const SystemSettingsScreen()),
        ),
        _tile(
          context,
          icon: Icons.store_mall_directory_outlined,
          titleKey: 'sh_branches',
          subtitleKey: 'sh_branches_sub',
          onTap: () => _push(context, const BranchesScreen()),
        ),
        const SizedBox(height: AppSpacing.lg),
        SectionHeader(
          title: hubText(strings, 'sh_section_appearance'),
          icon: Icons.palette_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        _tile(
          context,
          icon: Icons.palette_outlined,
          titleKey: 'sh_appearance',
          subtitleKey: 'sh_appearance_sub',
          onTap: () => _push(context, const SystemSettingsScreen()),
        ),
        const SizedBox(height: AppSpacing.lg),
        SectionHeader(
          title: hubText(strings, 'sh_section_users'),
          icon: Icons.people_alt_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        _tile(
          context,
          icon: Icons.manage_accounts_outlined,
          titleKey: 'sh_users',
          subtitleKey: 'sh_users_sub',
          onTap: () => _push(context, const UserManagementScreen()),
        ),
        _tile(
          context,
          icon: Icons.badge_outlined,
          titleKey: 'sh_employees',
          subtitleKey: 'sh_employees_sub',
          onTap: () => _push(context, const EmployeesScreen()),
        ),
        _tile(
          context,
          icon: Icons.fingerprint,
          titleKey: 'sh_attendance',
          subtitleKey: 'sh_attendance_sub',
          onTap: () => _push(context, const AttendanceScreen()),
        ),
        _tile(
          context,
          icon: Icons.fact_check_outlined,
          titleKey: 'sh_audit',
          subtitleKey: 'sh_audit_sub',
          onTap: () => _push(context, const AuditLogScreen()),
        ),
        const SizedBox(height: AppSpacing.lg),
        SectionHeader(
          title: hubText(strings, 'sh_section_sales'),
          icon: Icons.point_of_sale_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        _tile(
          context,
          icon: Icons.receipt_long_outlined,
          titleKey: 'sh_pos',
          subtitleKey: 'sh_pos_sub',
          onTap: () => _push(context, const StoreProfileScreen()),
        ),
        _tile(
          context,
          icon: Icons.table_restaurant_outlined,
          titleKey: 'sh_tables',
          subtitleKey: 'sh_tables_sub',
          onTap: () => _push(context, const TablesScreen()),
        ),
        _tile(
          context,
          icon: Icons.print_outlined,
          titleKey: 'sh_printing',
          subtitleKey: 'sh_printing_sub',
          onTap: () => _push(context, const ErpSettingsScreen()),
        ),
        _tile(
          context,
          icon: Icons.wifi_tethering,
          titleKey: 'sh_lan',
          subtitleKey: 'sh_lan_sub',
          onTap: () => _push(context, const SystemSettingsScreen()),
        ),
        _tile(
          context,
          icon: Icons.auto_awesome_outlined,
          titleKey: 'sh_extras',
          subtitleKey: 'sh_extras_sub',
          onTap: () => _push(context, const ExtrasHubScreen()),
        ),
        _tile(
          context,
          icon: Icons.notifications_active_outlined,
          titleKey: 'sh_notifications',
          subtitleKey: 'sh_notifications_sub',
          onTap: () => _push(context, const NotificationsScreen(initialTab: 2)),
        ),
        const SizedBox(height: AppSpacing.lg),
        SectionHeader(
          title: hubText(strings, 'sh_section_accounting'),
          icon: Icons.account_balance_wallet_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        _tile(
          context,
          icon: Icons.account_balance_wallet_outlined,
          titleKey: 'sh_accounting',
          subtitleKey: 'sh_accounting_sub',
          onTap: () => _push(context, const AccountingScreen()),
        ),
        _tile(
          context,
          icon: Icons.card_membership_outlined,
          titleKey: 'sh_plans',
          subtitleKey: 'sh_plans_sub',
          onTap: () => _push(context, const SubscriptionPlansScreen()),
        ),
        _tile(
          context,
          icon: Icons.card_giftcard_outlined,
          titleKey: 'sh_loyalty',
          subtitleKey: 'sh_loyalty_sub',
          onTap: () => _push(context, const LoyaltyScreen()),
        ),
        const SizedBox(height: AppSpacing.lg),
        SectionHeader(
          title: hubText(strings, 'sh_section_system'),
          icon: Icons.settings_suggest_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        _featureTile(
          context,
          icon: Icons.dns_outlined,
          title: featureText(strings, 'hub_mode_title'),
          subtitle: featureText(strings, 'hub_mode_desc'),
          onTap: () => _push(context, const HubModeScreen()),
        ),
        _featureTile(
          context,
          icon: Icons.workspace_premium_outlined,
          title: featureText(strings, 'license_title'),
          subtitle: featureText(strings, 'license_tier_basic_desc'),
          onTap: () => _push(context, const PlanLicenseScreen()),
        ),
        _tile(
          context,
          icon: Icons.backup_outlined,
          titleKey: 'sh_backup',
          subtitleKey: 'sh_backup_sub',
          onTap: () => _push(context, const BackupCenterScreen()),
        ),
        _featureTile(
          context,
          icon: Icons.folder_shared_outlined,
          title: featureText(strings, 'backup_public_title'),
          subtitle: featureText(strings, 'backup_public_desc'),
          onTap: () => _push(context, const PublicBackupScreen()),
        ),
        _tile(
          context,
          icon: Icons.workspace_premium_outlined,
          titleKey: 'sh_subscription',
          subtitleKey: 'sh_subscription_sub',
          onTap: () => _push(context, const TenantSubscriptionScreen()),
        ),
        _tile(
          context,
          icon: Icons.storage_outlined,
          titleKey: 'sh_data',
          subtitleKey: 'sh_data_sub',
          onTap: () => _push(context, const DataOverviewScreen()),
        ),
        _tile(
          context,
          icon: Icons.lock_outline,
          titleKey: 'sh_privacy',
          subtitleKey: 'sh_privacy_sub',
          onTap: () => _push(context, const AppLockSettingsScreen()),
        ),
        _tile(
          context,
          icon: Icons.delete_forever_outlined,
          titleKey: 'sh_erase',
          subtitleKey: 'sh_erase_sub',
          danger: true,
          onTap: () => _eraseAllData(context),
        ),
        _featureTile(
          context,
          icon: Icons.system_update_alt,
          title: updateText(strings, 'update_title'),
          subtitle: updateText(strings, 'update_desc'),
          onTap: () => _push(context, const UpdateScreen()),
        ),
        _tile(
          context,
          icon: Icons.info_outline,
          titleKey: 'sh_about',
          subtitleKey: 'sh_about_sub',
          onTap: () => _push(context, const AboutAppScreen()),
        ),
        const SizedBox(height: AppSpacing.xxl),
      ],
    );
  }
}
