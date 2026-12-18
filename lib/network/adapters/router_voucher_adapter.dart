import 'network_device_adapter.dart';

/// Router-specific operations used by voucher provisioning and enforcement.
///
/// A driver must implement only operations supported by the exact vendor,
/// model and firmware. Unsupported operations must throw
/// [UnsupportedError]; they must never report simulated success.
abstract interface class RouterVoucherAdapter implements NetworkDeviceAdapter {
  Future<RouterCapabilities> readCapabilities();

  /// Creates or updates a customer credential on the router/authentication
  /// server. The caller must persist the returned router identity before
  /// marking a voucher as provisioned.
  Future<VoucherProvisionResult> provisionVoucher({
    required String username,
    required String password,
    required String authenticationMethod,
    required int dataLimitBytes,
    required int usageTimeSeconds,
    required DateTime validUntil,
  });

  /// Removes or disables the credential on the router. A successful return
  /// means the device confirmed the change, not merely that a request was sent.
  Future<VoucherEnforcementResult> disableVoucher({
    required String routerVoucherId,
    required String reason,
  });

  /// Reads authoritative usage counters from the router/authentication server.
  Future<VoucherUsageSnapshot> readVoucherUsage({
    required String routerVoucherId,
  });
}

class RouterCapabilities {
  const RouterCapabilities({
    required this.hotspot,
    required this.pppoe,
    required this.createCredentials,
    required this.disableCredentials,
    required this.readUsageCounters,
    required this.firmware,
  });

  final bool hotspot;
  final bool pppoe;
  final bool createCredentials;
  final bool disableCredentials;
  final bool readUsageCounters;
  final String firmware;
}

class VoucherProvisionResult {
  const VoucherProvisionResult({
    required this.confirmed,
    this.routerVoucherId,
    this.message,
  });

  final bool confirmed;
  final String? routerVoucherId;
  final String? message;
}

class VoucherEnforcementResult {
  const VoucherEnforcementResult({
    required this.confirmed,
    this.message,
  });

  final bool confirmed;
  final String? message;
}

class VoucherUsageSnapshot {
  const VoucherUsageSnapshot({
    required this.downloadBytes,
    required this.uploadBytes,
    required this.remainingBytes,
    required this.remainingSeconds,
    required this.observedAt,
  });

  final int? downloadBytes;
  final int? uploadBytes;
  final int? remainingBytes;
  final int? remainingSeconds;
  final DateTime observedAt;
}
