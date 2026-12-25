import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../screens/server_connection_screen.dart';
import 'app_card.dart';
import '../l10n/ui_strings.dart';

/// بطاقة تنبيه في التطبيق الرسمي: إعدادات الشبكة/السيرفر اتنقلت لتطبيق
/// «سيرفر الشبكة» الخفيف.
class ServerAppNoticeCard extends StatelessWidget {
  const ServerAppNoticeCard({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return AppCard(
      onTap: () => Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => const ServerConnectionScreen()),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.dns_outlined, color: colors.info),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  tr('notice_moved_title'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  tr('notice_moved_body'),
                  style: TextStyle(color: colors.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
