import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'app_card.dart';

/// بطاقة تنبيه في التطبيق الرسمي: إعدادات الشبكة/السيرفر اتنقلت لتطبيق
/// «سيرفر الشبكة» الخفيف.
class ServerAppNoticeCard extends StatelessWidget {
  const ServerAppNoticeCard({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final english = Localizations.localeOf(context).languageCode == 'en';
    return AppCard(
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
                  english ? 'Server and network settings moved' : 'إعدادات السيرفر والشبكة اتقلت',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  english
                      ? 'Server mode, LAN menu, captive portal, devices, QR and printer connection are now in the separate “Network server” app. Install it on the server device; staff keep signing in to the server from here.'
                      : 'وضع السيرفر ومنيو الشبكة والبوابة والأجهزة والـ QR وربط الطابعة بقوا في تطبيق «سيرفر الشبكة» المنفصل. ثبّته على جهاز السيرفر؛ والموظفين لسه بيدخلوا على السيرفر من هنا.',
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
