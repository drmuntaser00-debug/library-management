import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// رسالة ودّية عند محاولة فتح شاشة غير مسموحة لحساب الموظف.
class NoAccessView extends StatelessWidget {
  const NoAccessView({
    super.key,
    this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  });

  final String? title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final colors = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: AppSpacing.pagePadding,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: colors.warning.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.lock_outline, color: colors.warning, size: 30),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                title ?? strings.t('no_access_title'),
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                message ?? strings.t('no_access_message'),
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: colors.muted),
              ),
              if (onAction != null) ...<Widget>[
                const SizedBox(height: AppSpacing.lg),
                FilledButton.icon(
                  onPressed: onAction,
                  icon: Icon(Icons.home_outlined, color: scheme.onPrimary),
                  label: Text(actionLabel ?? strings.t('no_access_home')),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
