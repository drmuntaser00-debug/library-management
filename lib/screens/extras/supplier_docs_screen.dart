import 'package:flutter/material.dart';

import '../../l10n/app_strings.dart';
import '../../l10n/extras_v5_strings.dart';
import '../../widgets/app_page.dart';
import 'supplier_quotes_tab.dart';
import 'supplier_returns_tab.dart';

/// عروض أسعار الموردين ومقارنتها ومرتجعات البضاعة.
class SupplierDocsScreen extends StatelessWidget {
  const SupplierDocsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    return DefaultTabController(
      length: 2,
      child: AppPage(
        title: v5Text(strings, 'x5_supplier_docs_title'),
        body: Column(
          children: <Widget>[
            TabBar(
              tabs: <Widget>[
                Tab(text: v5Text(strings, 'x5_quotes_tab')),
                Tab(text: v5Text(strings, 'x5_returns_tab')),
              ],
            ),
            const Expanded(
              child: TabBarView(
                children: <Widget>[
                  SupplierQuotesTab(),
                  SupplierReturnsTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
