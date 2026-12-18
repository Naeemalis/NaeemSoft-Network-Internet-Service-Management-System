import 'package:flutter_test/flutter_test.dart';
import 'package:naeemsoft_network/features/network/snmp_v2c_network_link_probe.dart';

void main() {
  test('SNMPv2c GET packet has the expected BER envelope', () {
    final packet = SnmpV2cBerCodec.getRequest(
      community: 'private-read-only', requestId: 1234,
      objectIdentifiers: ['1.3.6.1.2.1.1.5.0'],
    );
    expect(packet.first, 0x30);
    expect(packet, contains(0x04));
    expect(packet, contains(0xa0));
    expect(packet, contains(0x06));
  });

  test('SNMPv2c SET packet uses SET-REQUEST PDU and typed value', () {
    final packet = SnmpV2cBerCodec.setRequest(
      community: 'write-secret', requestId: 77,
      objectIdentifier: '1.3.6.1.2.1.1.6.0',
      valueTag: 0x04,
      valueBytes: SnmpV2cBerCodec.octetStringBytes('Roof cabinet'),
    );
    expect(packet.first, 0x30);
    expect(packet, contains(0xa3));
    expect(packet, contains(0x06));
    expect(packet, contains(0x04));
    expect(SnmpV2cBerCodec.integerBytes(2), [2]);
  });

  test('SNMP SET rejects an empty write community', () {
    expect(() => SnmpV2cBerCodec.setRequest(
      community: '', requestId: 1,
      objectIdentifier: '1.3.6.1.2.1.1.6.0',
      valueTag: 0x04, valueBytes: SnmpV2cBerCodec.octetStringBytes('Site'),
    ), throwsArgumentError);
  });

  test('SNMP GET rejects empty community and malformed OID', () {
    expect(() => SnmpV2cBerCodec.getRequest(community: '', requestId: 1,
      objectIdentifiers: ['1.3.6.1.2.1.1.1.0']), throwsArgumentError);
    expect(() => SnmpV2cBerCodec.getRequest(community: 'read', requestId: 1,
      objectIdentifiers: ['1.3.invalid']), throwsFormatException);
  });
}
