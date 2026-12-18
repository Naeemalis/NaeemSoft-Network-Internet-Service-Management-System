import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Stores SNMP v2c read communities outside SQLite in Android secure storage.
class SnmpCommunityVault {
  const SnmpCommunityVault({
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  }) : _storage = storage;
  final FlutterSecureStorage _storage;
  String _key(String linkStableKey) => 'naeemsoft.snmp.community.$linkStableKey';

  Future<void> write({required String linkStableKey, required String community}) async {
    if (linkStableKey.trim().isEmpty || community.isEmpty) {
      throw ArgumentError('معرّف خط الربط وSNMP community مطلوبان.');
    }
    await _storage.write(key: _key(linkStableKey.trim()), value: community);
  }
  Future<String?> read(String linkStableKey) => _storage.read(key: _key(linkStableKey.trim()));
  Future<void> delete(String linkStableKey) => _storage.delete(key: _key(linkStableKey.trim()));
}
