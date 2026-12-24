import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../navigation/app_nav.dart';
import '../navigation/home_section.dart';
import '../services/security/permissions.dart';
import '../state/app_settings_state.dart';
import '../state/auth_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'app_card.dart';
import 'section_header.dart';

/// «خريطة التطبيق»: كل الشاشات مرتبة في مجموعات واضحة على الصفحة الرئيسية.
class AppMapSection extends StatelessWidget {
  const AppMapSection({super.key, required this.onOpen});

  final void Function(HomeSection section) onOpen;

  void _openEntry(BuildContext context, AppNavEntry entry) {
    if (entry.section != null) {
      onOpen(entry.section!);
      return;
    }
    final builder = entry.builder;
    if (builder == null) return;
    Navigator.of(context).push<void>(MaterialPageRoute<void>(builder: builder));
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final settings = context.watch<AppSettingsState>();
    final user = context.watch<AuthState>().currentUser;
    final sections = visibleSectionsFor(user, settings.business);
    final groups = visibleAppNavGroups(user, sections, settings.business);
    if (groups.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SectionHeader(title: strings.t('app_map_title'), icon: Icons.map_outlined),
        const SizedBox(height: AppSpacing.xs),
        Text(
          strings.t('app_map_subtitle'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.md),
        for (final group in groups)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: _GroupCard(
              group: group,
              onTapEntry: (entry) => _openEntry(context, entry),
            ),
          ),
      ],
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.group, required this.onTapEntry});

  final AppNavGroupData group;
  final void Function(AppNavEntry entry) onTapEntry;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final groupColor = group.group == AppNavGroup.home ||
            group.group == AppNavGroup.settings
        ? scheme.primary
        : colors.info;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: groupColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
                child: Icon(group.group.icon, color: groupColor, size: 20),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      strings.t(group.group.titleKey),
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      strings.t(group.group.descKey),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final columns = (width / 96).floor().clamp(3, 6);
              final tileWidth =
                  (width - (columns - 1) * AppSpacing.sm) / columns;
              return Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: <Widget>[
                  for (final entry in group.entries)
                    SizedBox(
                      width: tileWidth,
                      child: _ShortcutTile(
                        entry: entry,
                        onTap: () => onTapEntry(entry),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({required this.entry, required this.onTap});

  final AppNavEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final settings = context.watch<AppSettingsState>();
    final scheme = Theme.of(context).colorScheme;
    final label = appNavEntryLabel(entry, settings, strings);
    return Material(
      color: colors.card,
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.10),
                  shape: BoxShape.circle,
                ),
                child: Icon(entry.icon, size: 18, color: scheme.primary),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, height: 1.2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
