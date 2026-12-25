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
import '../widgets/empty_state.dart';
import '../widgets/loading_state.dart';
import '../widgets/section_header.dart';

/// تقرير «حركة المستخدمين»: مين عمل إيه وامتى — من سجل التدقيق (بواسطة/نوع العملية/الوقت).
class UserActivityReportScreen extends StatefulWidget {
  const UserActivityReportScreen({super.key});

  @override
  State<UserActivityReportScreen> createState() => _UserActivityReportScreenState();
}

class _UserActivityReportScreenState extends State<UserActivityReportScreen> {
  bool _loading = true;
  String _period = 'all';
  String _user = 'all';
  List<UserActivitySummary> _summaries = <UserActivitySummary>[];
  List<AuditLogEntry> _entries = <AuditLogEntry>[];
  List<String> _users = <String>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  DateTime? get _from {
    final now = DateTime.now();
    switch (_period) {
      case 'today':
        return DateTime(now.year, now.month, now.day);
      case 'week':
        return now.subtract(const Duration(days: 7));
      case 'month':
        return DateTime(now.year, now.month, 1);
      default:
        return null;
    }
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final repo = context.read<AuditLogRepository>();
      final from = _from;
      final summaries = await repo.userActivity(from: from);
      final users = await repo.users();
      final entries = await repo.list(
        userName: _user == 'all' ? null : _user,
        from: from,
        limit: 200,
      );
      if (!mounted) return;
      setState(() {
        _summaries = summaries;
        _users = users;
        _entries = entries;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _actorLabel(AppStrings strings, String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return userActivityText(strings, 'ua_unknown');
    return trimmed;
  }

  String _actionLabel(AppStrings strings, String action) {
    final key = 'audit_action_$action';
    final label = saasText(strings, key);
    return label == key ? action : label;
  }

  String _entityLabel(AppStrings strings, String entity) {
    final key = 'audit_entity_$entity';
    final label = saasText(strings, key);
    return label == key ? entity : label;
  }

  Color _actionColor(AppColors colors, String action) {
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

  String _initial(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed.characters.first;
  }

  Widget _summaryCard(AppStrings strings, AppColors colors, UserActivitySummary summary) {
    final displayName = _actorLabel(strings, summary.userName);
    final last = summary.lastAt == null ? '' : Formatters.dateTime(summary.lastAt!);
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: <Widget>[
          CircleAvatar(radius: 18, child: Text(_initial(displayName))),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(displayName, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(
                  '${userActivityText(strings, 'ua_inserts')} ${summary.inserts} • '
                  '${userActivityText(strings, 'ua_updates')} ${summary.updates} • '
                  '${userActivityText(strings, 'ua_deletes')} ${summary.deletes}',
                  style: TextStyle(color: colors.muted, fontSize: 12),
                ),
                if (last.isNotEmpty)
                  Text(
                    '${userActivityText(strings, 'ua_last_activity')}: $last',
                    style: TextStyle(color: colors.muted, fontSize: 11),
                  ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Text(
                '${summary.total}',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
              ),
              Text(
                userActivityText(strings, 'ua_operations'),
                style: TextStyle(color: colors.muted, fontSize: 11),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _entryTile(AppStrings strings, AppColors colors, AuditLogEntry entry) {
    final color = _actionColor(colors, entry.action);
    final actor = (entry.userName ?? '').trim();
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.history, color: color, size: 20),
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
                    Expanded(
                      child: Text(
                        _entityLabel(strings, entry.entity),
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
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
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${userActivityText(strings, 'by_label')}: '
                    '${actor.isEmpty ? userActivityText(strings, 'ua_unknown') : actor}',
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
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final periodOptions = <AppFilterOption>[
      AppFilterOption(id: 'all', label: userActivityText(strings, 'ua_period_all')),
      AppFilterOption(id: 'today', label: userActivityText(strings, 'ua_period_today')),
      AppFilterOption(id: 'week', label: userActivityText(strings, 'ua_period_week')),
      AppFilterOption(id: 'month', label: userActivityText(strings, 'ua_period_month')),
    ];
    final userOptions = <AppFilterOption>[
      AppFilterOption(id: 'all', label: userActivityText(strings, 'ua_all_users')),
      for (final name in _users) AppFilterOption(id: name, label: name),
    ];
    final shownSummaries = _user == 'all'
        ? _summaries
        : _summaries.where((summary) => summary.userName == _user).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(userActivityText(strings, 'ua_title')),
        actions: <Widget>[
          IconButton(
            tooltip: strings.t('refresh'),
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: _loading
          ? LoadingState(message: strings.t('loading'))
          : Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                  child: AppFilterChips(
                    selectedId: _period,
                    onSelected: (value) {
                      setState(() => _period = value);
                      _load();
                    },
                    options: periodOptions,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
                  child: AppFilterChips(
                    selectedId: _user,
                    onSelected: (value) {
                      setState(() => _user = value);
                      _load();
                    },
                    options: userOptions,
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: AppSpacing.pagePadding,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: Text(
                            userActivityText(strings, 'ua_subtitle'),
                            style: TextStyle(color: colors.muted, fontSize: 12),
                          ),
                        ),
                        for (final summary in shownSummaries)
                          _summaryCard(strings, colors, summary),
                        if (shownSummaries.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                            child: Text(
                              userActivityText(strings, 'ua_empty'),
                              style: TextStyle(color: colors.muted, fontSize: 12),
                            ),
                          ),
                        const SizedBox(height: AppSpacing.sm),
                        SectionHeader(
                          title: userActivityText(strings, 'ua_recent'),
                          icon: Icons.history_edu_outlined,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        if (_entries.isEmpty)
                          EmptyState(
                            icon: Icons.history_edu_outlined,
                            title: userActivityText(strings, 'ua_empty'),
                          )
                        else
                          for (final entry in _entries) _entryTile(strings, colors, entry),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
