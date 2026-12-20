import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../../data/local/app_database.dart';
import '../auth/auth_repository.dart';
import 'snmp_community_vault.dart';
import 'snmp_v2c_network_link_probe.dart';

class SnmpWriteResult {
  const SnmpWriteResult({required this.deviceStableKey, required this.objectIdentifier,
    required this.appliedAt, required this.description});
  final String deviceStableKey;
  final String objectIdentifier;
  final DateTime appliedAt;
  final String description;
}

/// Executes a deliberately narrow set of standard MIB-II / IF-MIB writes.
/// SNMPv2c credentials are sent in clear text: use only on a trusted management
/// VLAN with strict ACLs. Prefer SNMPv3 authPriv or a vendor API where available.
class SnmpV2cDeviceWriter {
  SnmpV2cDeviceWriter({
    required this.vault,
    AppDatabase? database,
    this.port = 161,
    this.timeout = const Duration(seconds: 3),
  }) : _database = database ?? AppDatabase.instance;

  final SnmpCommunityVault vault;
  final AppDatabase _database;
  final int port;
  final Duration timeout;

  Future<SnmpWriteResult> setSystemContact({
    required AuthenticatedUser actor,
    required String deviceStableKey,
    required String managementAddress,
    required String contact,
  }) => _setString(
    actor: actor, deviceStableKey: deviceStableKey,
    managementAddress: managementAddress, oid: '1.3.6.1.2.1.1.4.0',
    value: contact, description: 'تعديل جهة اتصال الجهاز',
  );

  Future<SnmpWriteResult> setSystemLocation({
    required AuthenticatedUser actor,
    required String deviceStableKey,
    required String managementAddress,
    required String location,
  }) => _setString(
    actor: actor, deviceStableKey: deviceStableKey,
    managementAddress: managementAddress, oid: '1.3.6.1.2.1.1.6.0',
    value: location, description: 'تعديل موقع الجهاز',
  );

  Future<SnmpWriteResult> setInterfaceEnabled({
    required AuthenticatedUser actor,
    required String deviceStableKey,
    required String managementAddress,
    required int interfaceIndex,
    required bool enabled,
  }) async {
    if (interfaceIndex < 1 || interfaceIndex > 2147483647) {
      throw ArgumentError.value(interfaceIndex, 'interfaceIndex', 'رقم الواجهة غير صالح.');
    }
    final oid = '1.3.6.1.2.1.2.2.1.7.$interfaceIndex';
    return _set(
      actor: actor, deviceStableKey: deviceStableKey,
      managementAddress: managementAddress, oid: oid, valueTag: 0x02,
      valueBytes: SnmpV2cBerCodec.integerBytes(enabled ? 1 : 2),
      description: enabled ? 'تفعيل واجهة الشبكة' : 'تعطيل واجهة الشبكة',
    );
  }

  Future<SnmpWriteResult> _setString({
    required AuthenticatedUser actor,
    required String deviceStableKey,
    required String managementAddress,
    required String oid,
    required String value,
    required String description,
  }) {
    if (value.length > 255) throw ArgumentError('القيمة تتجاوز 255 حرفاً.');
    return _set(
      actor: actor, deviceStableKey: deviceStableKey,
      managementAddress: managementAddress, oid: oid, valueTag: 0x04,
      valueBytes: SnmpV2cBerCodec.octetStringBytes(value),
      description: description,
    );
  }

  Future<SnmpWriteResult> _set({
    required AuthenticatedUser actor,
    required String deviceStableKey,
    required String managementAddress,
    required String oid,
    required int valueTag,
    required Uint8List valueBytes,
    required String description,
  }) async {
    _requireControl(actor);
    final key = deviceStableKey.trim();
    final ip = InternetAddress.tryParse(managementAddress.trim());
    if (key.isEmpty || ip == null || ip.type != InternetAddressType.IPv4) {
      throw ArgumentError('معرّف الجهاز وعنوان IPv4 صالح مطلوبان.');
    }
    final community = await vault.readWriteCommunity(key);
    if (community == null || community.isEmpty) {
      throw StateError('لم تُحفظ بيانات SNMP write لهذا الجهاز في التخزين الآمن.');
    }
    final requestId = DateTime.now().microsecondsSinceEpoch & 0x7fffffff;
    final request = SnmpV2cBerCodec.setRequest(
      community: community, requestId: requestId, objectIdentifier: oid,
      valueTag: valueTag, valueBytes: valueBytes,
    );
    final response = await _send(ip, request);
    final values = SnmpV2cBerCodec.decodeResponse(response, expectedRequestId: requestId);
    final acknowledged = values[oid];
    if (acknowledged == null) {
      throw const FormatException('استجابة SET لا تحتوي على OID المطلوب؛ لم يتم تأكيد التعديل.');
    }
    if (acknowledged.tag != valueTag || !_sameBytes(acknowledged.bytes, valueBytes)) {
      throw const FormatException('استجابة SET لا تطابق القيمة المطلوبة؛ لم يتم تأكيد التعديل.');
    }
    final now = DateTime.now().toUtc();
    final db = await _database.database;
    await db.insert('audit_log', {
      'actor_user_id': actor.id,
      'action_key': 'network.device.snmp_set',
      'target_type': 'network_device',
      'target_id': key,
      'details_json': '{"oid":"$oid","operation":"$description","protocol":"SNMPv2c"}',
      'occurred_at': now.toIso8601String(),
    });
    return SnmpWriteResult(
      deviceStableKey: key, objectIdentifier: oid,
      appliedAt: now, description: description,
    );
  }

  Future<Uint8List> _send(InternetAddress ip, Uint8List request) async {
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    try {
      final completer = Completer<Uint8List>();
      final subscription = socket.listen((event) {
        if (event != RawSocketEvent.read || completer.isCompleted) return;
        final datagram = socket.receive();
        if (datagram == null ||
            datagram.port != port ||
            datagram.address.address != ip.address) return;
        completer.complete(datagram.data);
      });
      socket.send(request, ip, port);
      try {
        return await completer.future.timeout(timeout);
      } finally {
        await subscription.cancel();
      }
    } finally {
      socket.close();
    }
  }

  bool _sameBytes(Uint8List left, Uint8List right) {
    if (left.length != right.length) return false;
    for (var i = 0; i < left.length; i++) {
      if (left[i] != right[i]) return false;
    }
    return true;
  }

  void _requireControl(AuthenticatedUser actor) {
    if (actor.roleKey != 'system_manager' || !actor.can('network.devices.control')) {
      throw StateError('ليست لديك صلاحية تنفيذ أوامر الكتابة على أجهزة الشبكة.');
    }
  }
}
