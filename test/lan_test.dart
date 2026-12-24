import 'package:flutter_test/flutter_test.dart';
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
}
