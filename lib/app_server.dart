import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'l10n/app_strings.dart';
import 'screens/server/server_home_screen.dart';
import 'state/app_settings_state.dart';
import 'theme/app_theme.dart';

/// تطبيق «سيرفر الشبكة» الخفيف: يفتح مباشرة على شاشة السيرفر من غير تسجيل
/// دخول ولا شاشات نشاط، ويعيد استخدام كود السيرفر (المزامنة، المنيو، البوابة،
/// الأجهزة، الطابعة، النسخ الاحتياطي) فقط.
class ServerApp extends StatefulWidget {
  const ServerApp({super.key});

  @override
  State<ServerApp> createState() => _ServerAppState();
}

class _ServerAppState extends State<ServerApp> {
  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppSettingsState>();
    return MaterialApp(
      title: 'سيرفر الشبكة',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(settings.palette),
      darkTheme: AppTheme.dark(settings.palette),
      themeMode: settings.themeMode,
      locale: settings.locale,
      supportedLocales: AppStrings.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const ServerHomeScreen(),
    );
  }
}
