import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/audit_log_repository.dart';
import '../l10n/app_strings.dart';
import '../l10n/saas_strings.dart';
import '../l10n/user_activity_strings.dart';
import '../models/audit_log_entry.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/formatters.dart';
import '../widgets/app_card.dart';
import '../widgets/app_filter_chips.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/empty_state.dart';
import '../widgets/loading_state.dart';

/// سجل التدقيق: كل الإضافات والتعديلات والحذوفات المهمة بترتيب زمني.
class AuditLogScreen extends StatefulWidget {
  const AuditLogScreen({super.key});

  @override
  State<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends State<AuditLogScreen> {
  static const List<String> _entities = <String>[
    'all',
    'sales',
    'products',
    'subscribers',
    'payments',
    'subscriptions',
    'purchase_orders',
    'suppliers',
    'users',
    'branches',
    'tenant_subscriptions',
    'loyalty',
  ];

  bool _loading = true;
  String _entity = 'all';
  List<AuditLogEntry> _entries = <AuditLogEntry>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final list = await context.read<AuditLogRepository>().list(entity: _entity, limit: 300);
      if (!mounted) return;
      setState(() {
        _entries = list;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _entries = <AuditLogEntry>[];
          _loading = false;
        });
      }
    }
  }

  Future<void> _purgeOld() async {
    final strings = context.s;
    try {
      await context.read<AuditLogRepository>().purgeBefore(
            DateTime.now().subtract(const Duration(days: 90)),
          );
      if (!mounted) return;
      showAppSnackBar(context, saasText(strings, 'audit_cleared'), type: AppSnackType.success);
      await _load();
    } catch (error) {
      if (mounted) showAppSnackBar(context, '$error', type: AppSnackType.error);
    }
  }

  String _entityLabel(AppStrings strings, String entity) {
    final key = 'audit_entity_$entity';
    final label = saasText(strings, key);
    return label == key ? entity : label;
  }

  String _actionLabel(AppStrings strings, String action) {
    final key = 'audit_action_$action';
    final label = saasText(strings, key);
    return label == key ? action : label;
  }

  IconData _iconFor(String entity) {
    switch (entity) {
      case 'sales':
        return Icons.receipt_long_outlined;
      case 'products':
        return Icons.inventory_2_outlined;
      case 'subscribers':
        return Icons.people_alt_outlined;
      case 'payments':
        return Icons.payments_outlined;
      case 'subscriptions':
        return Icons.card_membership_outlined;
      case 'purchase_orders':
      case 'suppliers':
        return Icons.local_shipping_outlined;
      case 'users':
        return Icons.manage_accounts_outlined;
      case 'branches':
        return Icons.store_mall_directory_outlined;
      case 'tenant_subscriptions':
        return Icons.workspace_premium_outlined;
      case 'loyalty':
        return Icons.card_giftcard_outlined;
      default:
        return Icons.history;
    }
  }

  Color _colorFor(AppColors colors, String action) {
    switch (action) {
      case 'insert':
        return colors.success;
      case 'update':
        return colors.info;
      case 'delete':
        return colors.danger;
      default:
        return colors.muted;
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: <Widget>[
              Expanded(
                child: AppFilterChips(
                  selectedId: _entity,
                  onSelected: (value) {
                    setState(() => _entity = value);
                    _load();
                  },
                  options: <AppFilterOption>[
                    for (final entity in _entities)
                      AppFilterOption(
                        id: entity,
                        label: entity == 'all'
                            ? strings.t('all')
                            : _entityLabel(strings, entity),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: saasText(strings, 'audit_clear_old'),
                icon: const Icon(Icons.cleaning_services_outlined),
                onPressed: _purgeOld,
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? LoadingState(message: strings.t('loading'))
              : _entries.isEmpty
                  ? EmptyState(
                      icon: Icons.fact_check_outlined,
                      title: saasText(strings, 'audit_empty'),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: AppSpacing.pagePadding,
                        itemCount: _entries.length,
                        itemBuilder: (context, index) {
                          final entry = _entries[index];
                          final color = _colorFor(colors, entry.action);
                          return AppCard(
                            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                            padding: const EdgeInsets.all(AppSpacing.md),
                            child: Row(
                              children: <Widget>[
                                Icon(_iconFor(entry.entity), color: color, size: 20),
                                const SizedBox(width: AppSpacing.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Row(
                                        children: <Widget>[
                                          Text(
                                            _actionLabel(strings, entry.action),
                                            style: TextStyle(
                                              color: color,
                                              fontWeight: FontWeight.w700,
                                              fontSize: 12,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            _entityLabel(strings, entry.entity),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 12.5,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if ((entry.summary ?? '').isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 2),
                                          child: Text(
                                            entry.summary!,
                                            style: TextStyle(color: colors.muted, fontSize: 12),
                                          ),
                                        ),
                                      if ((entry.userName ?? '').trim().isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 2),
                                          child: Text(
                                            '${userActivityText(strings, 'by_label')}: ${entry.userName!.trim()}',
                                            style: TextStyle(color: colors.muted, fontSize: 11.5),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                Text(
                                  Formatters.dateTime(entry.createdAt),
                                  style: TextStyle(color: colors.muted, fontSize: 11),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }
}
