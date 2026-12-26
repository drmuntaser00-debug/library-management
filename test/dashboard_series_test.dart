import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/models/models.dart';
import 'package:library_management/navigation/app_nav.dart';
import 'package:library_management/navigation/home_section.dart';
import 'package:library_management/services/analytics/daily_series.dart';

Sale _sale({
  required int id,
  required DateTime date,
  required double total,
  String status = 'completed',
  DateTime? deletedAt,
}) =>
    Sale(
      id: id,
      invoiceNumber: 'INV-$id',
      customerName: 'عميل',
      subtotal: total,
      totalAmount: total,
      paidAmount: total,
      status: status,
      saleDate: date,
      createdAt: date,
      updatedAt: date,
      deletedAt: deletedAt,
    );

void main() {
  group('daily revenue series', () {
    test('builds one bucket per day, oldest first, summing completed sales only', () {
      final now = DateTime(2026, 12, 25, 15);
      final series = buildDailySeries(
        <Sale>[
          _sale(id: 1, date: DateTime(2026, 12, 25, 10), total: 100),
          _sale(id: 2, date: DateTime(2026, 12, 25, 12), total: 50),
          _sale(id: 3, date: DateTime(2026, 12, 24, 9), total: 75.5),
          _sale(id: 4, date: DateTime(2026, 12, 20, 9), total: 30),
          _sale(id: 5, date: DateTime(2026, 12, 18, 9), total: 999),
          _sale(id: 6, date: DateTime(2026, 12, 25, 11), total: 500, status: 'cancelled'),
          _sale(
            id: 7,
            date: DateTime(2026, 12, 24, 11),
            total: 400,
            deletedAt: DateTime(2026, 12, 24, 12),
          ),
        ],
        days: 7,
        reference: now,
      );
      expect(series.length, 7);
      expect(series.first.day, DateTime(2026, 12, 19));
      expect(series.last.day, DateTime(2026, 12, 25));
      expect(series.first.total, 0);
      expect(series[1].total, 30);
      expect(series[5].total, 75.5);
      expect(series.last.total, 150);
      expect(series.last.label, '25/12');
    });
  });

  group('app navigation', () {
    test('groups follow a clean logical order', () {
      expect(
        kAppNavGroups.map((g) => g.group).toList(),
        <AppNavGroup>[
          AppNavGroup.home,
          AppNavGroup.sales,
          AppNavGroup.inventory,
          AppNavGroup.customers,
          AppNavGroup.kitchen,
          AppNavGroup.people,
          AppNavGroup.finance,
          AppNavGroup.tools,
          AppNavGroup.settings,
        ],
      );
    });

    test('entries have unique ids, unique icons and each section is listed once', () {
      final ids = <String>[];
      final icons = <IconData>[];
      final sections = <HomeSection>[];
      for (final group in kAppNavGroups) {
        expect(group.entries, isNotEmpty, reason: 'empty group ${group.group.name}');
        for (final entry in group.entries) {
          ids.add(entry.id);
          icons.add(entry.icon);
          if (entry.section != null) sections.add(entry.section!);
        }
      }
      expect(ids.toSet().length, ids.length, reason: 'duplicate nav id');
      expect(icons.toSet().length, icons.length, reason: 'duplicate nav icon');
      expect(sections.toSet().length, sections.length, reason: 'duplicate section entry');
      final homeEntries =
          kAppNavGroups.firstWhere((g) => g.group == AppNavGroup.home).entries;
      expect(homeEntries.map((e) => e.id).toList(), <String>['dashboard']);
    });

    test('sales and finance groups start with the main screens', () {
      final salesIds = kAppNavGroups
          .firstWhere((g) => g.group == AppNavGroup.sales)
          .entries
          .map((e) => e.id)
          .toList();
      expect(salesIds, <String>['pos', 'tables', 'orders', 'sales', 'appointments', 'work_orders', 'hotel_rooms', 'online_store', 'daily_summary']);
      final financeIds = kAppNavGroups
          .firstWhere((g) => g.group == AppNavGroup.finance)
          .entries
          .map((e) => e.id)
          .toList();
      expect(financeIds.first, 'accounting');
      final inventoryIds = kAppNavGroups
          .firstWhere((g) => g.group == AppNavGroup.inventory)
          .entries
          .map((e) => e.id)
          .toList();
      expect(inventoryIds.first, 'products');
      expect(inventoryIds, contains('stocktake'));
    });
  });
}
