import 'package:flutter/material.dart';

import '../../l10n/app_strings.dart';
import '../../l10n/multi_network_strings.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_card.dart';

/// دليل التوصيل خطوة بخطوة للشبكات المتعددة والطوابق.
class MultiNetworkGuideScreen extends StatelessWidget {
  const MultiNetworkGuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final steps = <List<String>>[
      <String>['mn_guide_ap_title', 'mn_guide_ap_body'],
      <String>['mn_guide_hotspot_title', 'mn_guide_hotspot_body'],
      <String>['mn_guide_floors_title', 'mn_guide_floors_body'],
      <String>['mn_guide_isolation_title', 'mn_guide_isolation_body'],
      <String>['mn_guide_ports_title', 'mn_guide_ports_body'],
      <String>['mn_guide_db_title', 'mn_guide_db_body'],
      <String>['mn_guide_allow_title', 'mn_guide_allow_body'],
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(multiNetworkText(strings, 'mn_guide_title')),
      ),
      body: ListView(
        padding: AppSpacing.pagePadding,
        children: <Widget>[
          for (final step in steps)
            AppCard(
              margin: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    multiNetworkText(strings, step[0]),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    multiNetworkText(strings, step[1]),
                    style: TextStyle(color: colors.muted, fontSize: 12.5, height: 1.5),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
