import 'package:flutter/material.dart';

import '../../l10n/app_strings.dart';
import '../../l10n/extras_v5_strings.dart';
import '../../widgets/app_page.dart';
import 'campaigns_tab.dart';
import 'groups_tab.dart';

/// مجموعات العملاء/الوسوم والحملات التسويقية.
class CustomerGroupsScreen extends StatelessWidget {
  const CustomerGroupsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    return DefaultTabController(
      length: 2,
      child: AppPage(
        title: v5Text(strings, 'x5_groups_tab'),
        body: Column(
          children: <Widget>[
            TabBar(
              tabs: <Widget>[
                Tab(text: v5Text(strings, 'x5_groups_tab')),
                Tab(text: v5Text(strings, 'x5_campaigns_tab')),
              ],
            ),
            const Expanded(
              child: TabBarView(
                children: <Widget>[
                  GroupsTab(),
                  CampaignsTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
