import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/l10n/lan_strings.dart';
import 'package:library_management/services/lan/lan_menu_html.dart';

void main() {
  test('menu html embeds store, token, table and has no unreplaced placeholders', () {
    final html = buildMenuHtml(
      storeName: 'كافيه النور',
      token: 'abc123',
      tableId: 7,
      tableName: '7 - شرفة',
    );
    expect(html, contains('كافيه النور'));
    expect(html, contains("TOKEN = 'abc123'"));
    expect(html, contains('TABLE_ID = 7'));
    expect(html, contains('/api/menu'));
    expect(html, contains('/api/orders'));
    expect(html, isNot(contains('__TOKEN__')));
    expect(html, isNot(contains('__TABLE__')));
    expect(html, contains('dir="rtl"'));
  });

  test('menu html escapes store name and handles missing table', () {
    final html = buildMenuHtml(storeName: '<b>A&B</b>', token: 't');
    expect(html, contains('&lt;b&gt;A&amp;B&lt;/b&gt;'));
    expect(html, contains('TABLE_ID = null'));
  });

  test('menu html includes modern ordering UI: chips, cart bar, tracking and i18n', () {
    final html = buildMenuHtml(storeName: 'Cafe', token: 't', tableId: 3, tableName: '3');
    expect(html, contains('id="chips"'));
    expect(html, contains('id="cartBar"'));
    expect(html, contains('id="cartModal"'));
    expect(html, contains('id="confirmView"'));
    expect(html, contains('id="trackView"'));
    expect(html, contains('orderType'));
    expect(html, contains('dine_in'));
    expect(html, contains('takeaway'));
    expect(html, contains('delivery'));
    expect(html, contains('timeline'));
    expect(html, contains('lan_order_confirmed'));
    expect(html, contains('lan_track_order'));
    expect(html, contains('"ar"'));
    expect(html, contains('"en"'));
    expect(html, isNot(contains('__STORE__')));
    expect(html, isNot(contains('__STORE_JS__')));
    expect(html, isNot(contains('__TABLENAME_JS__')));
    expect(html, isNot(contains('__I18N__')));
  });

  test('lan strings pack exposes Arabic and English menu strings', () {
    final ar = lanStringsPack(english: false);
    final en = lanStringsPack(english: true);
    expect(ar['lan_track_order'], 'تتبع الطلب');
    expect(en['lan_track_order'], 'Track order');
    expect(ar['lan_order_confirmed'], isNotEmpty);
    expect(en['lan_order_confirmed'], 'Order confirmed');
  });
}
