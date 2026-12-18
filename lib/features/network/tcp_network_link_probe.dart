import 'dart:io';

import 'network_link_probe.dart';

/// Generic baseline probe. It confirms only that a management TCP endpoint
/// on the far side is reachable; it does not measure radio quality or link capacity.
class TcpManagementLinkProbe implements NetworkLinkProbe {
  const TcpManagementLinkProbe();
  @override
  String get protocol => 'tcp';

  static const _ports = <int>[443, 80, 22, 8291, 8729, 8728, 8080];

  @override
  Future<NetworkLinkProbeSnapshot> inspect(NetworkLink link) async {
    final address = link.managementAddress?.trim() ?? '';
    final ip = InternetAddress.tryParse(address);
    if (ip == null) {
      return NetworkLinkProbeSnapshot(
        linkStableKey: link.stableKey,
        observedAt: DateTime.now().toUtc(),
        reachable: false,
        detail: 'لا يوجد عنوان IP صالح لقياس وصول خط الربط.',
      );
    }
    for (final port in _ports) {
      final watch = Stopwatch()..start();
      Socket? socket;
      try {
        socket = await Socket.connect(ip, port,
            timeout: const Duration(milliseconds: 800));
        watch.stop();
        return NetworkLinkProbeSnapshot(
          linkStableKey: link.stableKey,
          observedAt: DateTime.now().toUtc(),
          reachable: true,
          latencyMs: watch.elapsedMicroseconds / 1000,
          detail: 'تم الوصول إلى عنوان الإدارة عبر TCP؛ لا تتوفر قراءة RF من هذا المجس.',
        );
      } on SocketException {
        // Try the next known management port.
      } on HttpException {
        // Continue to the next port.
      } on IOException {
        // A filtered or closed port is not a successful probe.
      } finally {
        socket?.destroy();
      }
    }
    return NetworkLinkProbeSnapshot(
      linkStableKey: link.stableKey,
      observedAt: DateTime.now().toUtc(),
      reachable: false,
      detail: 'لم يستجب أي منفذ إدارة مفحوص؛ هذا لا يثبت انقطاع الوصلة اللاسلكية.',
    );
  }
}
