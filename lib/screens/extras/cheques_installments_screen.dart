import 'package:flutter/material.dart';

import '../../l10n/app_strings.dart';
import '../../l10n/extras_v5_strings.dart';
import '../../theme/app_spacing.dart';
import '../../widgets/app_page.dart';
import 'cheques_tab.dart';
import 'installments_tab.dart';

/// شاشة الشيكات الآجلة وأقساط العملاء.
class ChequesInstallmentsScreen extends StatelessWidget {
  const ChequesInstallmentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    return DefaultTabController(
      length: 2,
      child: AppPage(
        title: v5Text(strings, 'x5_cheques_tab'),
        body: Column(
          children: <Widget>[
            TabBar(
              tabs: <Widget>[
                Tab(text: v5Text(strings, 'x5_cheques_tab')),
                Tab(text: v5Text(strings, 'x5_installments_tab')),
              ],
            ),
            const Expanded(
              child: TabBarView(
                children: <Widget>[
                  ChequesTab(),
                  InstallmentsTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// مسافة موحدة داخل التبويبات.
const EdgeInsets kChequesListPadding = EdgeInsets.all(AppSpacing.lg);
