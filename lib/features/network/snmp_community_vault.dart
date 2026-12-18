import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Stores SNMP v2c read communities outside SQLite in Android secure storage.
class SnmpCommunityVault {
  const SnmpCommunityVault({
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  }) : _storage = storage;
  final FlutterSecureStorage _storage;
  String _key(String linkStableKey) => 'naeemsoft.snmp.community.$linkStableKey';
  String _writeKey(String deviceStableKey) => 'naeemsoft.snmp.write-community.$deviceStableKey';

  Future<void> writeWriteCommunity({required String deviceStableKey, required String community}) async {
    if (deviceStableKey.trim().isEmpty || community.isEmpty) {
      throw ArgumentError('معرّف الجهاز وSNMP write community مطلوبان.');
    }
    await _storage.write(key: _writeKey(deviceStableKey.trim()), value: community);
  }

  Future<String?> readWriteCommunity(String deviceStableKey) =>
      _storage.read(key: _writeKey(deviceStableKey.trim()));

  Future<void> deleteWriteCommunity(String deviceStableKey) =>
      _storage.delete(key: _writeKey(deviceStableKey.trim()));

  Future<void> write({required String linkStableKey, required String community}) async {
    if (linkStableKey.trim().isEmpty || community.isEmpty) {
      throw ArgumentError('معرّف خط الربط وSNMP community مطلوبان.');
    }
    await _storage.write(key: _key(linkStableKey.trim()), value: community);
  }
  Future<String?> read(String linkStableKey) => _storage.read(key: _key(linkStableKey.trim()));
  Future<void> delete(String linkStableKey) => _storage.delete(key: _key(linkStableKey.trim()));
}
