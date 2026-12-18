import 'package:flutter_test/flutter_test.dart';
import 'package:naeemsoft_network/features/network/network_link_probe.dart';

class _FakeProbe implements NetworkLinkProbe {
  _FakeProbe(this.protocol);
  @override
  final String protocol;
  @override
  Future<NetworkLinkProbeSnapshot> inspect(NetworkLink link) async =>
      NetworkLinkProbeSnapshot(
        linkStableKey: link.stableKey,
        observedAt: DateTime.utc(2026),
        reachable: true,
        latencyMs: 12,
      );
}

void main() {
  test('registry resolves protocol names case-insensitively', () {
    final registry = NetworkLinkProbeRegistry(probes: [_FakeProbe('SNMP-v2c')]);
    expect(registry.resolve('snmp-V2C'), isNotNull);
    expect(registry.supportedProtocols, ['snmp-v2c']);
  });

  test('registry rejects blank and duplicate protocols', () {
    final registry = NetworkLinkProbeRegistry();
    expect(() => registry.register(_FakeProbe('  ')), throwsArgumentError);
    registry.register(_FakeProbe('api'));
    expect(() => registry.register(_FakeProbe('API')), throwsStateError);
  });

  test('snapshot keeps unavailable physical metrics null', () {
    final snapshot = NetworkLinkProbeSnapshot(
      linkStableKey: 'link-a',
      observedAt: DateTime.utc(2026),
      reachable: true,
    );
    expect(snapshot.rssiDbm, isNull);
    expect(snapshot.snrDb, isNull);
    expect(snapshot.txRateBps, isNull);
  });
}
