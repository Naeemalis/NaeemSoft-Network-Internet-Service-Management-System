import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart';

/// PBKDF2-HMAC-SHA256 password hashing; plaintext passwords are never stored.
class PasswordHasher {
  PasswordHasher() : _algorithm = Pbkdf2(
    macAlgorithm: Hmac.sha256(), iterations: 310000, bits: 256,
  );
  final Pbkdf2 _algorithm;

  Future<({String hash, String salt})> hash(String password) async {
    final random = Random.secure();
    final salt = List<int>.generate(16, (_) => random.nextInt(256));
    final key = await _algorithm.deriveKey(
      secretKey: SecretKey(utf8.encode(password)), nonce: salt,
    );
    return (hash:base64Encode(await key.extractBytes()), salt:base64Encode(salt));
  }

  Future<bool> verify({required String password, required String encodedHash, required String encodedSalt}) async {
    final key = await _algorithm.deriveKey(
      secretKey: SecretKey(utf8.encode(password)), nonce: base64Decode(encodedSalt),
    );
    final actual = await key.extractBytes();
    final expected = base64Decode(encodedHash);
    if (actual.length != expected.length) return false;
    var difference = 0;
    for (var i = 0; i < actual.length; i++) {
      difference |= actual[i] ^ expected[i];
    }
    return difference == 0;
  }
}
