import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Creates unique voucher credentials. Passwords are AES-GCM encrypted;
/// the installation key is kept in Android secure storage, never in SQLite.
class VoucherCredentialStore {
  VoucherCredentialStore({
    FlutterSecureStorage? storage,
    AesGcm? cipher,
  }) : _storage = storage ?? const FlutterSecureStorage(),
       _cipher = cipher ?? AesGcm.with256bits();

  static const _keyName = 'naeemsoft_network_voucher_key_v1';
  final FlutterSecureStorage _storage;
  final AesGcm _cipher;
  final Random _random = Random.secure();
  static const _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789';

  Future<List<int>> _keyBytes() async {
    var encoded = await _storage.read(key: _keyName);
    if (encoded == null) {
      final bytes = List<int>.generate(32, (_) => _random.nextInt(256));
      encoded = base64Encode(bytes);
      await _storage.write(key: _keyName, value: encoded);
    }
    final bytes = base64Decode(encoded);
    if (bytes.length != 32) {
      throw StateError('مفتاح تشفير الكروت غير صالح؛ لا يمكن متابعة التوليد.');
    }
    return bytes;
  }

  String _randomText(int length) => String.fromCharCodes(
    List<int>.generate(length, (_) => _alphabet.codeUnitAt(_random.nextInt(_alphabet.length))),
  );

  Future<({String username, String encryptedPassword, String nonce, String mac})>
      createCredential() async {
    final username = 'NS' + DateTime.now().microsecondsSinceEpoch.toString() + _randomText(4);
    final password = _randomText(12);
    final nonce = List<int>.generate(12, (_) => _random.nextInt(256));
    final box = await _cipher.encrypt(
      utf8.encode(password),
      secretKey: SecretKey(await _keyBytes()),
      nonce: nonce,
      aad: utf8.encode(username),
    );
    return (
      username: username,
      encryptedPassword: base64Encode(box.cipherText),
      nonce: base64Encode(box.nonce),
      mac: base64Encode(box.mac.bytes),
    );
  }

  Future<String> revealPassword({
    required String username,
    required String encryptedPassword,
    required String nonce,
    required String mac,
  }) async {
    final box = SecretBox(
      base64Decode(encryptedPassword),
      nonce: base64Decode(nonce),
      mac: Mac(base64Decode(mac)),
    );
    final clear = await _cipher.decrypt(
      box,
      secretKey: SecretKey(await _keyBytes()),
      aad: utf8.encode(username),
    );
    return utf8.decode(clear);
  }
}
