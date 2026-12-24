import 'package:flutter/material.dart';

import '../../l10n/app_strings.dart';
import '../../l10n/extras_v5_strings.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_page.dart';
import '../../widgets/section_header.dart';
import 'app_lock_settings_screen.dart';
import 'cheques_installments_screen.dart';
import 'customer_groups_screen.dart';
import 'license_alerts_screen.dart';
import 'product_images_screen.dart';
import 'report_builder_screen.dart';
import 'shifts_screen.dart';
import 'stocktake_screen.dart';
import 'supplier_docs_screen.dart';
import 'tv_dashboard_screen.dart';

/// مركز المزايا الإضافية: مدخل واحد لكل الشاشات الجديدة.
class ExtrasHubScreen extends StatelessWidget {
  const ExtrasHubScreen({super.key});

  Widget _entry(
    BuildContext context, {
    required IconData icon,
    required String titleKey,
    required String subtitleKey,
    required WidgetBuilder builder,
  }) {
    final strings = context.s;
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: builder)),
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
                  Text(v5Text(strings, titleKey), style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(v5Text(strings, subtitleKey), style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            const Icon(Icons.chevron_left),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    return AppPage(
      title: v5Text(strings, 'x5_hub_title'),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: <Widget>[
          SectionHeader(title: v5Text(strings, 'x5_hub_section'), icon: Icons.auto_awesome_outlined),
          const SizedBox(height: AppSpacing.sm),
          _entry(
            context,
            icon: Icons.request_quote_outlined,
            titleKey: 'x5_cheques_tab',
            subtitleKey: 'x5_hub_cheques_sub',
            builder: (_) => const ChequesInstallmentsScreen(),
          ),
          _entry(
            context,
            icon: Icons.local_offer_outlined,
            titleKey: 'x5_groups_tab',
            subtitleKey: 'x5_hub_groups_sub',
            builder: (_) => const CustomerGroupsScreen(),
          ),
          _entry(
            context,
            icon: Icons.qr_code_scanner,
            titleKey: 'x5_stocktake_title',
            subtitleKey: 'x5_hub_stocktake_sub',
            builder: (_) => const StocktakeScreen(),
          ),
          _entry(
            context,
            icon: Icons.event_available_outlined,
            titleKey: 'x5_shifts_title',
            subtitleKey: 'x5_hub_shifts_sub',
            builder: (_) => const ShiftsScreen(),
          ),
          _entry(
            context,
            icon: Icons.local_shipping_outlined,
            titleKey: 'x5_supplier_docs_title',
            subtitleKey: 'x5_hub_supplier_sub',
            builder: (_) => const SupplierDocsScreen(),
          ),
          _entry(
            context,
            icon: Icons.verified_outlined,
            titleKey: 'x5_licenses_title',
            subtitleKey: 'x5_hub_licenses_sub',
            builder: (_) => const LicenseAlertsScreen(),
          ),
          _entry(
            context,
            icon: Icons.table_chart_outlined,
            titleKey: 'x5_report_builder_title',
            subtitleKey: 'x5_hub_reports_sub',
            builder: (_) => const ReportBuilderScreen(),
          ),
          _entry(
            context,
            icon: Icons.tv_outlined,
            titleKey: 'x5_tv_title',
            subtitleKey: 'x5_hub_tv_sub',
            builder: (_) => const TvDashboardScreen(),
          ),
          _entry(
            context,
            icon: Icons.image_outlined,
            titleKey: 'x5_images_title',
            subtitleKey: 'x5_hub_images_sub',
            builder: (_) => const ProductImagesScreen(),
          ),
          _entry(
            context,
            icon: Icons.lock_outline,
            titleKey: 'x5_lock_settings_title',
            subtitleKey: 'x5_hub_lock_sub',
            builder: (_) => const AppLockSettingsScreen(),
          ),
        ],
      ),
    );
  }
}
