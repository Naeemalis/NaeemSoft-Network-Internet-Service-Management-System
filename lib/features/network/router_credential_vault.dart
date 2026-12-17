import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class RouterCredentials {
  const RouterCredentials({required this.username, required this.password});
  final String username;
  final String password;
}

/// Keeps router management secrets outside SQLite in Android secure storage.
class RouterCredentialVault {
  const RouterCredentialVault({
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  }) : _storage = storage;

  final FlutterSecureStorage _storage;

  Future<void> write({
    required String reference,
    required String username,
    required String password,
  }) async {
    if (reference.trim().isEmpty || username.trim().isEmpty || password.isEmpty) {
      throw ArgumentError('بيانات اعتماد الراوتر غير مكتملة.');
    }
    await _storage.write(
      key: reference,
      value: jsonEncode({'username': username.trim(), 'password': password}),
    );
  }

  Future<RouterCredentials?> read(String reference) async {
    final raw = await _storage.read(key: reference);
    if (raw == null) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic> ||
        decoded['username'] is! String || decoded['password'] is! String) {
      throw const FormatException('بيانات اعتماد الراوتر المخزنة غير صالحة.');
    }
    return RouterCredentials(
      username: decoded['username'] as String,
      password: decoded['password'] as String,
    );
  }

  Future<void> delete(String reference) => _storage.delete(key: reference);
}
