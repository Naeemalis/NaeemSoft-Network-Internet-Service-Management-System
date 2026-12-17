import 'package:flutter_test/flutter_test.dart';
import 'package:naeemsoft_network/features/auth/password_hasher.dart';

void main() {
  group('PasswordHasher', () {
    final hasher = PasswordHasher();

    test('hashes and verifies the original password', () async {
      const password = 'Strong-Local-Password-2026';
      final result = await hasher.hash(password);

      expect(result.hash, isNot(equals(password)));
      expect(result.salt, isNotEmpty);
      expect(await hasher.verify(
        password: password,
        encodedHash: result.hash,
        encodedSalt: result.salt,
      ), isTrue);
    });

    test('rejects a different password', () async {
      final result = await hasher.hash('Strong-Local-Password-2026');

      expect(await hasher.verify(
        password: 'Wrong-Password-2026',
        encodedHash: result.hash,
        encodedSalt: result.salt,
      ), isFalse);
    });

    test('uses a fresh salt for each password hash', () async {
      const password = 'Strong-Local-Password-2026';
      final first = await hasher.hash(password);
      final second = await hasher.hash(password);

      expect(first.salt, isNot(equals(second.salt)));
      expect(first.hash, isNot(equals(second.hash)));
    });
  });
}
