import 'dart:async';
class NetworkLink {
  const NetworkLink({required this.stableKey, required this.sourceDeviceKey,
    required this.targetDeviceKey, required this.linkType, required this.probeProtocol,
    this.managementAddress, this.interfaceName, this.status = 'unknown', this.lastProbeAt, this.lastSeenAt});
  final String stableKey, sourceDeviceKey, targetDeviceKey, linkType, probeProtocol;
  final String? managementAddress, interfaceName, status, lastProbeAt, lastSeenAt;
}
class NetworkLinkProbeSnapshot {
  const NetworkLinkProbeSnapshot({required this.linkStableKey, required this.observedAt,
    required this.reachable, this.latencyMs, this.packetLossPercent, this.jitterMs,
    this.rssiDbm, this.snrDb, this.txRateBps, this.rxRateBps, this.txBytes,
    this.rxBytes, this.interfaceState, this.detail});
  final String linkStableKey;
  final DateTime observedAt;
  final bool reachable;
  final double? latencyMs, packetLossPercent, jitterMs, rssiDbm, snrDb;
  final int? txRateBps, rxRateBps, txBytes, rxBytes;
  final String? interfaceState, detail;
}
/// Device-specific implementations must report only metrics actually exposed by hardware.
abstract interface class NetworkLinkProbe {
  String get protocol;
  Future<NetworkLinkProbeSnapshot> inspect(NetworkLink link);
}
class NetworkLinkProbeRegistry {
  NetworkLinkProbeRegistry({Iterable<NetworkLinkProbe> probes = const []}) {
    for (final probe in probes) { register(probe); }
  }
  final Map<String, NetworkLinkProbe> _probes = {};
  void register(NetworkLinkProbe probe) {
    final key = probe.protocol.trim().toLowerCase();
    if (key.isEmpty) throw ArgumentError('معرّف بروتوكول المجس فارغ.');
    if (_probes.containsKey(key)) throw StateError('يوجد مجس مسجل مسبقاً لهذا البروتوكول.');
    _probes[key] = probe;
  }
  NetworkLinkProbe? resolve(String protocol) => _probes[protocol.trim().toLowerCase()];
  List<String> get supportedProtocols => List.unmodifiable(_probes.keys.toList()..sort());
}
