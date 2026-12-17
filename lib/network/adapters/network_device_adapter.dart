/// Vendor-neutral contract for router and network-device integrations.
///
/// Implementations must report only capabilities supported by the real device
/// and firmware. Never fabricate session counters or disconnect success.
abstract interface class NetworkDeviceAdapter {
  String get vendor;
  String get deviceId;

  Future<DeviceHealth> readHealth();

  Future<List<ActiveCustomerSession>> readActiveSessions();

  Future<DisconnectResult> disconnectSession(String sessionId);
}

class DeviceHealth {
  const DeviceHealth({
    required this.reachable,
    required this.checkedAt,
    this.latencyMs,
    this.signalQuality,
    this.detail,
  });

  final bool reachable;
  final DateTime checkedAt;
  final int? latencyMs;
  final double? signalQuality;
  final String? detail;
}

class ActiveCustomerSession {
  const ActiveCustomerSession({
    required this.sessionId,
    required this.username,
    required this.authenticationMethod,
    required this.startedAt,
    this.voucherCode,
    this.ipAddress,
    this.macAddress,
    this.accessPointName,
    this.downloadBytes,
    this.uploadBytes,
    this.remainingBytes,
    this.remainingSeconds,
    this.lastUpdatedAt,
  });

  final String sessionId;
  final String username;
  final String authenticationMethod;
  final DateTime startedAt;
  final String? voucherCode;
  final String? ipAddress;
  final String? macAddress;
  final String? accessPointName;
  final int? downloadBytes;
  final int? uploadBytes;
  final int? remainingBytes;
  final int? remainingSeconds;
  final DateTime? lastUpdatedAt;
}

class DisconnectResult {
  const DisconnectResult({
    required this.confirmed,
    this.message,
  });

  final bool confirmed;
  final String? message;
}
