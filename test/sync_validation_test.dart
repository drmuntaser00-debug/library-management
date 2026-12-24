import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/services/sync/sync_validation.dart';

Map<String, dynamic> _product({int id = 1, String updatedAt = '2026-12-24T10:00:00.000'}) =>
    <String, dynamic>{
      'id': id,
      'name': 'قلم',
      'sell_price': 5.0,
      'stock': 10.0,
      'unit': 'قطعة',
      'created_at': '2026-12-20T10:00:00.000',
      'updated_at': updatedAt,
    };

void main() {
  group('SyncValidator.validateRow', () {
    test('accepts a well formed row', () {
      final result = SyncValidator.validateRow('products', _product());
      expect(result.ok, isTrue, reason: result.error);
      expect(result.row!['name'], 'قلم');
      expect(result.row!['sell_price'], 5.0);
    });

    test('rejects unknown tables', () {
      final result = SyncValidator.validateRow('settings', <String, dynamic>{'id': 1});
      expect(result.ok, isFalse);
      expect(result.error, 'UNKNOWN_TABLE');
    });

    test('rejects unknown columns (no table tampering)', () {
      final row = _product()..['evil_column'] = 'x';
      final result = SyncValidator.validateRow('products', row);
      expect(result.ok, isFalse);
      expect(result.error, 'UNKNOWN_COLUMN:evil_column');
    });

    test('rejects password hash/salt pushed by a device', () {
      final row = <String, dynamic>{
        'id': 2,
        'username': 'cashier1',
        'password_hash': 'x',
        'role': 'cashier',
        'created_at': '2026-12-20T10:00:00.000',
        'updated_at': '2026-12-20T10:00:00.000',
      };
      final result = SyncValidator.validateRow('users', row);
      expect(result.ok, isFalse);
      expect(result.error, 'FORBIDDEN_COLUMN:password_hash');
    });

    test('rejects wrong types and bad ids', () {
      expect(
        SyncValidator.validateRow('products', _product()..['sell_price'] = 'free').ok,
        isFalse,
      );
      expect(
        SyncValidator.validateRow('products', _product()..['id'] = '1').error,
        'INVALID_INT:id',
      );
      expect(
        SyncValidator.validateRow('products', _product()..['id'] = 0).error,
        'INVALID_ID',
      );
    });

    test('rejects very long text and strips control chars', () {
      final long = SyncValidator.validateRow(
        'products',
        _product()..['name'] = 'a' * (SyncLimits.maxTextLength + 1),
      );
      expect(long.ok, isFalse);
      expect(long.error, 'TOO_LONG:name');

      final dirty = SyncValidator.validateRow(
        'products',
        _product()..['name'] = 'قلم script',
      );
      expect(dirty.ok, isTrue);
      expect(dirty.row!['name'], 'قلم script');
    });

    test('rejects invalid or missing timestamps', () {
      final row = _product()..remove('updated_at');
      expect(SyncValidator.validateRow('products', row).error, 'MISSING_UPDATED_AT');
      final bad = _product()..['updated_at'] = 'not-a-date';
      expect(SyncValidator.validateRow('products', bad).error, 'INVALID_DATE:updated_at');
    });

    test('forces the branch of a branch-bound device', () {
      final result = SyncValidator.validateRow(
        'sales',
        <String, dynamic>{
          'id': 9,
          'invoice_number': 'INV-1',
          'subtotal': 10.0,
          'total_amount': 10.0,
          'branch_id': 7,
          'sale_date': '2026-12-24T09:00:00.000',
          'created_at': '2026-12-24T09:00:00.000',
          'updated_at': '2026-12-24T09:00:00.000',
        },
        forceBranchId: 3,
      );
      expect(result.ok, isTrue, reason: result.error);
      expect(result.row!['branch_id'], 3);
    });
  });

  group('SyncValidator.sanitizeIncomingRow', () {
    test('drops secrets and unknown columns coming from the hub', () {
      final clean = SyncValidator.sanitizeIncomingRow('users', <String, dynamic>{
        'id': 1,
        'username': 'admin',
        'password_hash': 'h',
        'password_salt': 's',
        'unknown_col': 5,
        'full_name': 'منتصر',
      });
      expect(clean.containsKey('password_hash'), isFalse);
      expect(clean.containsKey('password_salt'), isFalse);
      expect(clean.containsKey('unknown_col'), isFalse);
      expect(clean['full_name'], 'منتصر');
    });
  });

  test('batch limits are bounded', () {
    expect(SyncLimits.maxPayloadBytes, 2 * 1024 * 1024);
    expect(SyncLimits.maxRowsPerPush, lessThanOrEqualTo(500));
    expect(SyncValidator.isTableAllowed('settings'), isFalse);
    expect(SyncValidator.isTableAllowed('sync_outbox'), isFalse);
  });
}
