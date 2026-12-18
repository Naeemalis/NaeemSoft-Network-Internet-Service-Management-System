import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'network_link_probe.dart';
import 'snmp_community_vault.dart';

class SnmpValue {
  const SnmpValue({required this.tag, required this.bytes});
  final int tag;
  final Uint8List bytes;
  BigInt? get integer {
    if (![0x02, 0x41, 0x42, 0x43, 0x46].contains(tag)) return null;
    var result = BigInt.zero;
    for (final byte in bytes) { result = (result << 8) | BigInt.from(byte); }
    return result;
  }
  String get text => String.fromCharCodes(bytes);
}

/// Small BER codec for SNMPv2c GET and GET-RESPONSE messages.
class SnmpV2cBerCodec {
  static Uint8List setRequest({required String community, required int requestId,
    required String objectIdentifier, required int valueTag, required Uint8List valueBytes}) {
    if (community.isEmpty) throw ArgumentError('SNMP write community مطلوبة.');
    final binding = _tlv(0x30, _join([
      _encodeOid(objectIdentifier),
      _tlv(valueTag, valueBytes),
    ]));
    final bindings = _tlv(0x30, binding);
    final pdu = _tlv(0xa3, _join([
      _encodeInteger(requestId), _encodeInteger(0), _encodeInteger(0), bindings,
    ]));
    return _tlv(0x30, _join([
      _encodeInteger(1),
      _tlv(0x04, Uint8List.fromList(community.codeUnits)),
      pdu,
    ]));
  }

  static Uint8List integerBytes(int value) {
    if (value < 0) throw ArgumentError.value(value, 'value', 'SNMP integer must be non-negative.');
    var remaining = value;
    final bytes = <int>[];
    do { bytes.insert(0, remaining & 0xff); remaining >>= 8; } while (remaining != 0);
    if ((bytes.first & 0x80) != 0) bytes.insert(0, 0);
    return Uint8List.fromList(bytes);
  }

  static Uint8List octetStringBytes(String value) => Uint8List.fromList(value.codeUnits);
  static Uint8List getRequest({required String community, required int requestId,
    required List<String> objectIdentifiers}) {
    if (community.isEmpty || objectIdentifiers.isEmpty) {
      throw ArgumentError('SNMP community و OID list مطلوبان.');
    }
    final bindings = _tlv(0x30, _join(objectIdentifiers.map((oid) =>
      _tlv(0x30, _join([_encodeOid(oid), _tlv(0x05, Uint8List(0))])))));
    final pdu = _tlv(0xa0, _join([
      _encodeInteger(requestId), _encodeInteger(0), _encodeInteger(0), bindings,
    ]));
    return _tlv(0x30, _join([
      _encodeInteger(1), _tlv(0x04, Uint8List.fromList(community.codeUnits)), pdu,
    ]));
  }

  static Map<String, SnmpValue> decodeResponse(Uint8List packet,
      {required int expectedRequestId}) {
    final root = _readTlv(packet, 0);
    if (root.tag != 0x30 || root.end != packet.length) {
      throw const FormatException('SNMP response BER envelope is invalid.');
    }
    var offset = _readTlv(packet, root.contentStart).end;
    offset = _readTlv(packet, offset).end; // community
    final pdu = _readTlv(packet, offset);
    if (pdu.tag != 0xa2) throw const FormatException('SNMP response is not GET-RESPONSE.');
    var p = pdu.contentStart;
    final requestId = _readTlv(packet, p); p = requestId.end;
    if (_decodeInteger(packet, requestId) != BigInt.from(expectedRequestId)) {
      throw const FormatException('SNMP response request-id mismatch.');
    }
    final errorStatus = _readTlv(packet, p); p = errorStatus.end;
    final errorIndex = _readTlv(packet, p); p = errorIndex.end;
    final status = _decodeInteger(packet, errorStatus);
    if (status != BigInt.zero) throw FormatException('SNMP agent returned error status $status.');
    final list = _readTlv(packet, p);
    if (list.tag != 0x30) throw const FormatException('SNMP varbind list is invalid.');
    final result = <String, SnmpValue>{};
    p = list.contentStart;
    while (p < list.end) {
      final binding = _readTlv(packet, p); p = binding.end;
      if (binding.tag != 0x30) throw const FormatException('SNMP varbind is invalid.');
      var item = binding.contentStart;
      final oid = _readTlv(packet, item); item = oid.end;
      final value = _readTlv(packet, item);
      result[_decodeOid(packet, oid)] = SnmpValue(tag: value.tag,
        bytes: Uint8List.fromList(packet.sublist(value.contentStart, value.end)));
    }
    return Map.unmodifiable(result);
  }

  static Uint8List _encodeOid(String oid) {
    final parts = oid.split('.').where((p) => p.isNotEmpty).map(int.parse).toList();
    if (parts.length < 2 || parts[0] > 2 || parts[1] < 0 ||
        (parts[0] < 2 && parts[1] > 39)) {
      throw ArgumentError.value(oid, 'oid', 'Invalid object identifier.');
    }
    final encoded = <int>[];
    _appendBase128(encoded, parts[0] * 40 + parts[1]);
    for (final part in parts.skip(2)) {
      if (part < 0) throw ArgumentError.value(oid, 'oid', 'Negative OID arc.');
      _appendBase128(encoded, part);
    }
    return _tlv(0x06, Uint8List.fromList(encoded));
  }

  static String _decodeOid(Uint8List packet, _Tlv oid) {
    final bytes = packet.sublist(oid.contentStart, oid.end);
    if (bytes.isEmpty) throw const FormatException('Empty SNMP OID.');
    final arcs = <int>[]; var value = 0;
    for (final byte in bytes) {
      value = (value << 7) | (byte & 0x7f);
      if ((byte & 0x80) == 0) { arcs.add(value); value = 0; }
    }
    if ((bytes.last & 0x80) != 0 || arcs.isEmpty) {
      throw const FormatException('Malformed SNMP OID.');
    }
    final first = arcs.removeAt(0);
    final firstArc = first < 40 ? 0 : first < 80 ? 1 : 2;
    return [firstArc, first - firstArc * 40, ...arcs].join('.');
  }

  static void _appendBase128(List<int> output, int value) {
    final chunks = <int>[value & 0x7f]; var remaining = value >> 7;
    while (remaining > 0) { chunks.insert(0, remaining & 0x7f); remaining >>= 7; }
    for (var i = 0; i < chunks.length - 1; i++) { output.add(chunks[i] | 0x80); }
    output.add(chunks.last);
  }

  static Uint8List _encodeInteger(int value) {
    var v = value; final bytes = <int>[];
    do { bytes.insert(0, v & 0xff); v >>= 8; } while (v != 0);
    if ((bytes.first & 0x80) != 0) bytes.insert(0, 0);
    return _tlv(0x02, Uint8List.fromList(bytes));
  }

  static BigInt _decodeInteger(Uint8List packet, _Tlv tlv) {
    var value = BigInt.zero;
    for (final byte in packet.sublist(tlv.contentStart, tlv.end)) {
      value = (value << 8) | BigInt.from(byte);
    }
    return value;
  }

  static Uint8List _tlv(int tag, Uint8List content) {
    final length = <int>[];
    if (content.length < 128) { length.add(content.length); }
    else {
      var value = content.length; final bytes = <int>[];
      while (value > 0) { bytes.insert(0, value & 0xff); value >>= 8; }
      length.add(0x80 | bytes.length); length.addAll(bytes);
    }
    return Uint8List.fromList([tag, ...length, ...content]);
  }

  static Uint8List _join(Iterable<Uint8List> values) =>
      Uint8List.fromList(values.expand((v) => v).toList());

  static _Tlv _readTlv(Uint8List packet, int offset) {
    if (offset + 2 > packet.length) throw const FormatException('Truncated BER TLV.');
    final tag = packet[offset++]; var length = packet[offset++];
    if ((length & 0x80) != 0) {
      final count = length & 0x7f;
      if (count == 0 || count > 4 || offset + count > packet.length) {
        throw const FormatException('Invalid BER length.');
      }
      length = 0;
      for (var i = 0; i < count; i++) { length = (length << 8) | packet[offset++]; }
    }
    final end = offset + length;
    if (end > packet.length) throw const FormatException('BER value exceeds packet length.');
    return _Tlv(tag, offset, end);
  }
}

class SnmpV2cNetworkLinkProbe implements NetworkLinkProbe {
  const SnmpV2cNetworkLinkProbe({required this.vault, this.port = 161,
    this.timeout = const Duration(seconds: 3)});
  final SnmpCommunityVault vault;
  final int port;
  final Duration timeout;
  @override
  String get protocol => 'snmp';

  @override
  Future<NetworkLinkProbeSnapshot> inspect(NetworkLink link) async {
    final address = link.managementAddress?.trim() ?? '';
    final ip = InternetAddress.tryParse(address);
    if (ip == null) throw const FormatException('SNMP يحتاج عنوان IP صالحاً لجهاز الإدارة.');
    final community = await vault.read(link.stableKey);
    if (community == null || community.isEmpty) {
      throw StateError('لم تُحفظ SNMP community لهذا الخط في التخزين الآمن.');
    }
    final index = int.tryParse(link.interfaceName?.trim() ?? '');
    final oids = <String>[
      '1.3.6.1.2.1.1.1.0', '1.3.6.1.2.1.1.5.0',
      if (index != null && index > 0) ...[
        '1.3.6.1.2.1.2.2.1.8.$index',
        '1.3.6.1.2.1.31.1.1.1.6.$index',
        '1.3.6.1.2.1.31.1.1.1.10.$index',
        '1.3.6.1.2.1.2.2.1.10.$index',
        '1.3.6.1.2.1.2.2.1.16.$index',
      ],
    ];
    final requestId = DateTime.now().microsecondsSinceEpoch & 0x7fffffff;
    final packet = await _send(ip, SnmpV2cBerCodec.getRequest(
      community: community, requestId: requestId, objectIdentifiers: oids));
    final values = SnmpV2cBerCodec.decodeResponse(packet, expectedRequestId: requestId);
    final status = index == null ? null : values['1.3.6.1.2.1.2.2.1.8.$index']?.integer;
    final inCounter = index == null ? null :
      (values['1.3.6.1.2.1.31.1.1.1.6.$index']?.integer ??
       values['1.3.6.1.2.1.2.2.1.10.$index']?.integer);
    final outCounter = index == null ? null :
      (values['1.3.6.1.2.1.31.1.1.1.10.$index']?.integer ??
       values['1.3.6.1.2.1.2.2.1.16.$index']?.integer);
    final statusLabel = switch (status?.toInt()) {
      1 => 'up', 2 => 'down', 3 => 'testing', 4 => 'unknown',
      5 => 'dormant', 6 => 'notPresent', 7 => 'lowerLayerDown',
      _ => 'notReported',
    };
    final reachable = values.containsKey('1.3.6.1.2.1.1.1.0') ||
        values.containsKey('1.3.6.1.2.1.1.5.0');
    return NetworkLinkProbeSnapshot(
      linkStableKey: link.stableKey, observedAt: DateTime.now().toUtc(),
      reachable: reachable, txBytes: _safeCounter(outCounter),
      rxBytes: _safeCounter(inCounter), interfaceState: statusLabel,
      detail: 'SNMPv2c GET نجح؛ sysName=' +
        (values['1.3.6.1.2.1.1.5.0']?.text ?? 'غير متاح') +
        '؛ sysDescr=' + (values['1.3.6.1.2.1.1.1.0']?.text ?? 'غير متاح') +
        (index == null ? '؛ لم يُحدد IF-MIB index، لذا لم تُقرأ عدادات الواجهة.' : '') +
        (inCounter == null || outCounter == null
          ? '؛ عدادات 64-bit/32-bit غير متاحة أو الواجهة غير مدعومة.' : ''),
    );
  }

  int? _safeCounter(BigInt? value) {
    if (value == null) return null;
    final maximum = BigInt.parse('9223372036854775807');
    return (value > maximum ? maximum : value).toInt();
  }

  Future<Uint8List> _send(InternetAddress ip, Uint8List request) async {
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    try {
      final completer = Completer<Uint8List>();
      final subscription = socket.listen((event) {
        if (event != RawSocketEvent.read || completer.isCompleted) return;
        final datagram = socket.receive();
        if (datagram != null) completer.complete(datagram.data);
      });
      socket.send(request, ip, port);
      try { return await completer.future.timeout(timeout); }
      finally { await subscription.cancel(); }
    } finally { socket.close(); }
  }
}

class _Tlv {
  const _Tlv(this.tag, this.contentStart, this.end);
  final int tag, contentStart, end;
}
