import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/l10n/desktop_server_strings.dart';
import 'package:library_management/l10n/nav_strings.dart';
import 'package:library_management/l10n/strings_ar.dart';
import 'package:library_management/l10n/strings_en.dart';
import 'package:library_management/services/desktop/desktop_server_controller.dart';
import 'package:library_management/services/lan/lan_addresses.dart';

void main() {
  test('LAN addresses: private networks first, duplicates removed', () {
    final sorted = LanAddresses.sortForDisplay(<String>[
      '8.8.8.8',
      '192.168.1.20',
      ' 192.168.1.20 ',
      '10.0.0.5',
      '172.16.4.9',
      '',
    ]);
    expect(sorted, <String>['10.0.0.5', '172.16.4.9', '192.168.1.20', '8.8.8.8']);
    expect(LanAddresses.isPrivateV4('192.168.0.10'), isTrue);
    expect(LanAddresses.isPrivateV4('172.32.0.1'), isFalse);
    expect(LanAddresses.isPrivateV4('127.0.0.1'), isFalse);
  });

  test('server status tooltip shows port and device count', () {
    final stoppedAr = DesktopServerStatus.tooltip(
      running: false,
      port: 8090,
      devices: 0,
      english: false,
    );
    expect(stoppedAr, 'وضع السيرفر متوقف');

    final runningEn = DesktopServerStatus.tooltip(
      running: true,
      port: 8090,
      devices: 2,
      english: true,
    );
    expect(runningEn, contains('8090'));
    expect(runningEn, contains('2 devices'));

    final runningAr = DesktopServerStatus.tooltip(
      running: true,
      port: 8080,
      devices: 1,
      english: false,
    );
    expect(runningAr, contains('8080'));
    expect(runningAr, contains('1 جهاز'));
  });

  test('desktop server strings exist in Arabic and English', () {
    const keys = <String>[
      'desktop_server_title',
      'desktop_server_toggle',
      'desktop_server_running',
      'desktop_server_stopped',
      'desktop_addresses_title',
      'desktop_hub_section',
      'desktop_menu_section',
      'desktop_opt_start_with_windows',
      'desktop_opt_close_to_tray',
      'desktop_tray_quit',
      'desktop_scan_desktop_unsupported',
    ];
    for (final key in keys) {
      expect(desktopServerText(AppStringsAr, key), isNot(key), reason: 'ar:$key');
      expect(desktopServerText(AppStringsEn, key), isNot(key), reason: 'en:$key');
    }
    expect(
      desktopServerFormat(AppStringsEn, 'desktop_tray_running_tip', <String, Object>{
        'port': 8090,
        'devices': 3,
      }),
      contains('8090'),
    );
    expect(kNavStringsAr['nav_server_console'], isNotNull);
    expect(kNavStringsEn['nav_server_console'], isNotNull);
  });
}
