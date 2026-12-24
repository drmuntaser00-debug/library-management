import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/services/lan/wifi_qr.dart';

void main() {
  group('WifiQr payload', () {
    test('open network uses nopass without P', () {
      expect(WifiQr.payload(ssid: 'ShopWiFi'), 'WIFI:T:nopass;S:ShopWiFi;;');
      expect(WifiQr.isOpen(''), isTrue);
      expect(WifiQr.isOpen('   '), isTrue);
    });

    test('secured network uses WPA with SSID and password', () {
      expect(
        WifiQr.payload(ssid: 'ShopWiFi', password: 'pass1234'),
        'WIFI:T:WPA;S:ShopWiFi;P:pass1234;;',
      );
      expect(WifiQr.isOpen('pass1234'), isFalse);
    });

    test('empty ssid gives empty payload', () {
      expect(WifiQr.payload(ssid: '  ', password: 'x'), '');
    });

    test('escapes special characters in ssid and password', () {
      expect(
        WifiQr.payload(ssid: 'Cafe;One', password: 'a:b,c"d\\e'),
        'WIFI:T:WPA;S:Cafe\\;One;P:a\\:b\\,c\\"d\\\\e;;',
      );
    });
  });
}
