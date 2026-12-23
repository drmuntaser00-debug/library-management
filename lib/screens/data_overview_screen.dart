import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/database/database_schema.dart';
import '../data/repositories/auth_repository.dart';
import '../data/repositories/branch_repository.dart';
import '../data/repositories/employee_repository.dart';
import '../data/repositories/product_repository.dart';
import '../data/repositories/sales_repository.dart';
import '../data/repositories/subscriber_repository.dart';
import '../data/repositories/subscription_plan_repository.dart';
import '../l10n/app_strings.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_card.dart';
import '../widgets/info_row.dart';
import '../widgets/loading_state.dart';

/// ملخص سريع لعدد السجلات في كل جدول.
class DataOverviewScreen extends StatefulWidget {
  const DataOverviewScreen({super.key});

  @override
  State<DataOverviewScreen> createState() => _DataOverviewScreenState();
}

class _DataOverviewScreenState extends State<DataOverviewScreen> {
  bool _loading = true;
  Map<String, String> _counts = <String, String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    final subscriberRepo = context.read<SubscriberRepository>();
    final productRepo = context.read<ProductRepository>();
    final salesRepo = context.read<SalesRepository>();
    final employeeRepo = context.read<EmployeeRepository>();
    final authRepo = context.read<AuthRepository>();
    final planRepo = context.read<SubscriptionPlanRepository>();
    final branchRepo = context.read<BranchRepository>();

    final subscribers = await subscriberRepo.count();
    final products = (await productRepo.inventoryStats())['totalProducts'] as int? ?? 0;
    final sales = (await salesRepo.listSales(limit: 5000)).length;
    final employees = await employeeRepo.count();
    final users = (await authRepo.listUsers()).length;
    final plans = (await planRepo.list()).length;
    final branches = await branchRepo.count();

    if (!mounted) return;
    setState(() {
      _counts = <String, String>{
        'data_subscribers': '$subscribers',
        'data_products': '$products',
        'data_sales': '$sales',
        'data_employees': '$employees',
        'data_users': '$users',
        'data_plans': '$plans',
        'data_branches': '$branches',
        'data_db_version': '${DatabaseSchema.version}',
      };
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    if (_loading) return LoadingState(message: strings.t('loading'));
    return ListView(
      padding: AppSpacing.pagePadding,
      children: <Widget>[
        AppCard(
          child: Column(
            children: <Widget>[
              for (final entry in _counts.entries)
                InfoRow(label: strings.t(entry.key), value: entry.value),
            ],
          ),
        ),
      ],
    );
  }
}
