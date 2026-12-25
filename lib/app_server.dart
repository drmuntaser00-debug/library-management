import 'package:flutter/material.dart';
import 'l10n/current_locale.dart';
import 'screens/licensing/license_gate.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'data/repositories/settings_repository.dart';
import 'l10n/app_strings.dart';
import 'services/desktop/desktop_shell.dart';
import 'services/platform/desktop_platform.dart';
import 'services/sync/hub_client_mode.dart';
import 'state/lan_server_state.dart';
import 'state/lan_sync_state.dart';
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
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _startDesktopShell());
  }

  /// نسخة الكمبيوتر: أيقونة شريط النظام، التشغيل مع ويندوز، والسيرفر شغال في الخلفية.
  void _startDesktopShell() {
    if (!isDesktopPlatform || DesktopShell.instance.started) return;
    try {
      DesktopShell.instance
          .start(
            settingsRepository: Provider.of<SettingsRepository>(context, listen: false),
            lanSync: Provider.of<LanSyncState>(context, listen: false),
            lanServer: Provider.of<LanServerState>(context, listen: false),
            hubClientService: Provider.of<HubClientService>(context, listen: false),
            appSettings: Provider.of<AppSettingsState>(context, listen: false),
          )
          .catchError((_) {});
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppSettingsState>();
    CurrentStrings.value = AppLocalizations.forLocale(settings.locale);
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
      builder: (context, child) => LicenseGate(allowServerLogin: false, child: child ?? const SizedBox.shrink()),
    );
  }
}
