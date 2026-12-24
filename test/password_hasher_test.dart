import 'package:flutter_test/flutter_test.dart';
import 'package:library_management/services/security/password_hasher.dart';

void main() {
  group('PasswordHasher', () {
    test('same password and salt produce same hash', () {
      final salt = PasswordHasher.generateSalt();
      final hash1 = PasswordHasher.hash('secret123', salt);
      final hash2 = PasswordHasher.hash('secret123', salt);
      expect(hash1, hash2);
    });

    test('different salts produce different hashes', () {
      final salt1 = PasswordHasher.generateSalt();
      final salt2 = PasswordHasher.generateSalt();
      expect(salt1, isNot(salt2));
      expect(
        PasswordHasher.hash('secret123', salt1),
        isNot(PasswordHasher.hash('secret123', salt2)),
      );
    });

    test('verify accepts correct password and rejects wrong one', () {
      final salt = PasswordHasher.generateSalt();
      final hash = PasswordHasher.hash('secret123', salt);
      expect(PasswordHasher.verify('secret123', salt, hash), isTrue);
      expect(PasswordHasher.verify('wrong-pass', salt, hash), isFalse);
    });
  });
}
