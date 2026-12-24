import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/data/repositories/accounting_repository.dart';
import 'package:library_management/services/accounting/ledger.dart';

void main() {
  group('expense category keys', () {
    test('every category has a unique storage key', () {
      final values = expenseCategoryKeys.values.toList();
      expect(expenseCategoryKeys.length, ExpenseCategory.values.length);
      expect(values.toSet().length, values.length);
    });

    test('round trip keeps the category', () {
      for (final category in ExpenseCategory.values) {
        final key = expenseCategoryKeys[category];
        expect(expenseCategoryFromKey(key), category);
      }
    });

    test('unknown key falls back to other', () {
      expect(expenseCategoryFromKey('not_a_category'), ExpenseCategory.other);
      expect(expenseCategoryFromKey(null), ExpenseCategory.other);
    });
  });

  group('status keys', () {
    test('expense status round trip and fallback', () {
      for (final status in ExpenseStatus.values) {
        expect(expenseStatusFromKey(expenseStatusKeys[status]), status);
      }
      expect(expenseStatusFromKey('weird'), ExpenseStatus.pending);
    });

    test('salary status round trip and fallback', () {
      for (final status in SalaryStatus.values) {
        expect(salaryStatusFromKey(salaryStatusKeys[status]), status);
      }
      expect(salaryStatusFromKey('weird'), SalaryStatus.unpaid);
    });
  });

  group('capital movement', () {
    test('parses a stored row', () {
      final movement = CapitalMovement.fromMap(<String, Object?>{
        'id': 4,
        'type': 'withdrawal',
        'amount': 1200.5,
        'date': '2026-06-01T00:00:00.000',
        'note': 'مسحوبات',
      });
      expect(movement.id, 4);
      expect(movement.isWithdrawal, isTrue);
      expect(movement.isInjection, isFalse);
      expect(movement.isOpening, isFalse);
      expect(movement.amount, 1200.5);
      expect(movement.date.year, 2026);
      expect(movement.note, 'مسحوبات');
    });

    test('missing fields fall back safely', () {
      final movement = CapitalMovement.fromMap(<String, Object?>{});
      expect(movement.type, 'injection');
      expect(movement.isInjection, isTrue);
      expect(movement.amount, 0);
    });
  });
}
