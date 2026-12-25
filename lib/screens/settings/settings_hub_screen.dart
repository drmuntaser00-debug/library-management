import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/database/app_database.dart';
import '../../domain/verticals/business_template.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/feature_strings.dart';
import '../../l10n/settings_hub_strings.dart';
import '../../l10n/update_strings.dart';
import '../../services/backup/backup_service.dart';
import '../../services/platform/desktop_platform.dart';
import '../../state/app_events.dart';
import '../../state/app_settings_state.dart';
import '../../state/auth_state.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_page.dart';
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
import '../extras/cheques_installments_screen.dart';
import '../extras/customer_groups_screen.dart';
import '../extras/license_alerts_screen.dart';
import '../extras/product_images_screen.dart';
import '../extras/report_builder_screen.dart';
import '../extras/shifts_screen.dart';
import '../extras/stocktake_screen.dart';
import '../extras/supplier_docs_screen.dart';
import '../extras/tv_dashboard_screen.dart';
import '../hub_mode_screen.dart';
import '../licensing/plan_license_screen.dart';
import '../login_screen.dart';
import '../loyalty_screen.dart';
import '../notifications_screen.dart';
import '../orders_screen.dart';
import '../pos_screen.dart';
import '../public_backup_screen.dart';
import '../study_cafe/study_cafe_home_screen.dart';
import '../subscription_plans_screen.dart';
import '../system_settings_screen.dart';
import '../tables_screen.dart';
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
    final business = context.watch<AppSettingsState>().business;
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
          subtitle: hubText(strings, 'sh_general_sub'),
          onTap: () => _pushSection(context, strings.t('settings_general'), const SystemSettingsScreen()),
        ),
        _tile(
          context,
          icon: Icons.store_mall_directory_outlined,
          title: hubText(strings, 'sh_branches'),
          subtitle: hubText(strings, 'sh_branches_sub'),
          onTap: () => _pushSection(context, hubText(strings, 'sh_branches'), const BranchesScreen()),
        ),
        _tile(
          context,
          icon: Icons.storage_outlined,
          title: hubText(strings, 'sh_data'),
          subtitle: hubText(strings, 'sh_data_sub'),
          onTap: () => _pushSection(context, hubText(strings, 'sh_data'), const DataOverviewScreen()),
        ),
        _section(context, hubText(strings, 'sh_section_users'), Icons.people_alt_outlined),
        _tile(
          context,
          icon: Icons.manage_accounts_outlined,
          title: hubText(strings, 'sh_users'),
          subtitle: hubText(strings, 'sh_users_sub'),
          onTap: () => _pushSection(context, hubText(strings, 'sh_users'), const UserManagementScreen()),
        ),
        _tile(
          context,
          icon: Icons.badge_outlined,
          title: hubText(strings, 'sh_employees'),
          subtitle: hubText(strings, 'sh_employees_sub'),
          onTap: () => _pushSection(context, hubText(strings, 'sh_employees'), const EmployeesScreen()),
        ),
        _tile(
          context,
          icon: Icons.fingerprint,
          title: hubText(strings, 'sh_attendance'),
          subtitle: hubText(strings, 'sh_attendance_sub'),
          onTap: () => _push(context, const AttendanceScreen()),
        ),
        _tile(
          context,
          icon: Icons.schedule_outlined,
          title: strings.t('nav_shifts'),
          subtitle: strings.t('nav_group_people_desc'),
          onTap: () => _push(context, const ShiftsScreen()),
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
        _section(context, hubText(strings, 'sh_section_sales'), Icons.point_of_sale_outlined),
        _tile(
          context,
          icon: Icons.point_of_sale_outlined,
          title: hubText(strings, 'sh_pos'),
          subtitle: hubText(strings, 'sh_pos_sub'),
          onTap: () => _pushSection(context, strings.t('nav_pos'), const PosScreen()),
        ),
        _tile(
          context,
          icon: Icons.receipt_long_outlined,
          title: strings.t('nav_orders'),
          subtitle: strings.t('nav_group_sales_desc'),
          onTap: () => _push(context, const OrdersScreen()),
        ),
        _tile(
          context,
          icon: Icons.table_restaurant_outlined,
          title: hubText(strings, 'sh_tables'),
          subtitle: hubText(strings, 'sh_tables_sub'),
          onTap: () => _pushSection(context, hubText(strings, 'sh_tables'), const TablesScreen()),
        ),
        _tile(
          context,
          icon: Icons.request_quote_outlined,
          title: strings.t('nav_cheques'),
          subtitle: strings.t('nav_group_customers_desc'),
          onTap: () => _push(context, const ChequesInstallmentsScreen()),
        ),
        _tile(
          context,
          icon: Icons.local_offer_outlined,
          title: strings.t('nav_customer_groups'),
          subtitle: strings.t('nav_customer_groups'),
          onTap: () => _push(context, const CustomerGroupsScreen()),
        ),
        _tile(
          context,
          icon: Icons.card_membership_outlined,
          title: hubText(strings, 'sh_plans'),
          subtitle: hubText(strings, 'sh_plans_sub'),
          onTap: () => _pushSection(context, hubText(strings, 'sh_plans'), const SubscriptionPlansScreen()),
        ),
        _tile(
          context,
          icon: Icons.card_giftcard_outlined,
          title: hubText(strings, 'sh_loyalty'),
          subtitle: hubText(strings, 'sh_loyalty_sub'),
          onTap: () => _pushSection(context, hubText(strings, 'sh_loyalty'), const LoyaltyScreen()),
        ),
        _tile(
          context,
          icon: Icons.qr_code_scanner,
          title: strings.t('nav_stocktake'),
          subtitle: strings.t('nav_group_inventory_desc'),
          onTap: () => _push(context, const StocktakeScreen()),
        ),
        _tile(
          context,
          icon: Icons.request_quote_outlined,
          title: strings.t('nav_supplier_docs'),
          subtitle: strings.t('nav_group_inventory_desc'),
          onTap: () => _push(context, const SupplierDocsScreen()),
        ),
        _tile(
          context,
          icon: Icons.image_outlined,
          title: strings.t('nav_product_images'),
          subtitle: strings.t('nav_product_images'),
          onTap: () => _push(context, const ProductImagesScreen()),
        ),
        _tile(
          context,
          icon: Icons.print_outlined,
          title: hubText(strings, 'sh_printing'),
          subtitle: hubText(strings, 'sh_printing_sub'),
          onTap: () => _push(context, const ErpSettingsScreen()),
        ),
        _tile(
          context,
          icon: Icons.wifi_tethering,
          title: hubText(strings, 'sh_lan'),
          subtitle: hubText(strings, 'sh_lan_sub'),
          onTap: () => _pushSection(context, strings.t('settings_general'), const SystemSettingsScreen()),
        ),
        _section(context, hubText(strings, 'sh_section_accounting'), Icons.account_balance_wallet_outlined),
        _tile(
          context,
          icon: Icons.account_balance_wallet_outlined,
          title: hubText(strings, 'sh_accounting'),
          subtitle: hubText(strings, 'sh_accounting_sub'),
          onTap: () => _push(context, const AccountingScreen()),
        ),
        _tile(
          context,
          icon: Icons.table_chart_outlined,
          title: strings.t('nav_report_builder'),
          subtitle: strings.t('nav_group_finance_desc'),
          onTap: () => _push(context, const ReportBuilderScreen()),
        ),
        _tile(
          context,
          icon: Icons.tv_outlined,
          title: strings.t('nav_tv'),
          subtitle: strings.t('nav_tv'),
          onTap: () => _push(context, const TvDashboardScreen()),
        ),
        _section(context, hubText(strings, 'sh_section_system'), Icons.settings_suggest_outlined),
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
          icon: Icons.notifications_active_outlined,
          title: hubText(strings, 'sh_notifications'),
          subtitle: hubText(strings, 'sh_notifications_sub'),
          onTap: () => _push(context, const NotificationsScreen(initialTab: 2)),
        ),
        if (business.id == BusinessTemplate.studyCafe.id)
          _tile(
            context,
            icon: Icons.local_library_outlined,
            title: strings.t('nav_study_cafe'),
            subtitle: strings.t('nav_study_cafe'),
            onTap: () => _push(context, const StudyCafeHomeScreen()),
          ),
        _tile(
          context,
          icon: Icons.verified_outlined,
          title: strings.t('nav_license_alerts'),
          subtitle: strings.t('nav_license_alerts'),
          onTap: () => _push(context, const LicenseAlertsScreen()),
        ),
        if (isDesktopPlatform)
          _tile(
            context,
            icon: Icons.dns_outlined,
            title: featureText(strings, 'hub_mode_title'),
            subtitle: featureText(strings, 'hub_mode_desc'),
            onTap: () => _push(context, const HubModeScreen()),
          )
        else
          _tile(
            context,
            icon: Icons.dns_outlined,
            title: 'سيرفر الشبكة',
            subtitle: 'إعدادات السيرفر والشبكة والأجهزة اتقلت لتطبيق «سيرفر الشبكة» المنفصل',
            onTap: () => showAppSnackBar(
              context,
              'ثبّت تطبيق «سيرفر الشبكة» على جهاز السيرفر لإدارة الشبكة والأجهزة.',
            ),
          ),
        _tile(
          context,
          icon: Icons.workspace_premium_outlined,
          title: featureText(strings, 'license_title'),
          subtitle: featureText(strings, 'license_tier_basic_desc'),
          onTap: () => _push(context, const PlanLicenseScreen()),
        ),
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
          icon: Icons.delete_forever_outlined,
          title: hubText(strings, 'sh_erase'),
          subtitle: hubText(strings, 'sh_erase_sub'),
          danger: true,
          onTap: () => _eraseAllData(context),
        ),
        _tile(
          context,
          icon: Icons.logout,
          title: strings.t('nav_logout'),
          subtitle: strings.t('settings_logout_hint'),
          danger: true,
          onTap: () => _logout(context),
        ),
        const SizedBox(height: AppSpacing.xxl),
      ],
    );
  }
}
