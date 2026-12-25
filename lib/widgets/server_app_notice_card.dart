import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../screens/server_connection_screen.dart';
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
                  english ? 'Server and network settings moved' : 'إعدادات السيرفر والشبكة اتنقلت',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  english
                      ? 'Server mode, LAN menu, captive portal, devices, QR and printer connection are now in the separate “Network server” app. Install it on the server device, then connect to it from Server connection here.'
                      : 'وضع السيرفر ومنيو الشبكة والبوابة والأجهزة والـ QR وربط الطابعة بقوا في تطبيق «سيرفر الشبكة» المنفصل. ثبّته على جهاز السيرفر، ومن هنا اتصل بيه من «الاتصال بالسيرفر».',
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
