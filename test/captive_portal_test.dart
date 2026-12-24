import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/services/lan/lan_portal_html.dart';

void main() {
  group('captive portal probe paths', () {
    test('recognizes Android, iOS and Windows probes', () {
      expect(isCaptivePortalProbePath('/generate_204'), isTrue);
      expect(isCaptivePortalProbePath('/gen_204'), isTrue);
      expect(isCaptivePortalProbePath('/hotspot-detect.html'), isTrue);
      expect(isCaptivePortalProbePath('/connecttest.txt'), isTrue);
      expect(isCaptivePortalProbePath('/ncsi.txt'), isTrue);
      expect(isCaptivePortalProbePath('/menu'), isFalse);
      expect(isCaptivePortalProbePath('/portal'), isFalse);
    });

    test('portal page redirects to the menu with meta refresh and JS', () {
      final html = buildPortalHtml(
        storeName: 'مقهى <النور>',
        menuUrl: '/menu?t=3&k=abc',
      );
      expect(html, contains('http-equiv="refresh"'));
      expect(html, contains('content="0;url=/menu?t=3&amp;k=abc"'));
      expect(html, contains("window.location.replace('/menu?t=3&k=abc')"));
      expect(html, contains('مقهى &lt;النور&gt;'));
    });
  });
}
