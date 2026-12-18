import '../auth/auth_repository.dart';
import 'network_link_probe.dart';
import 'network_link_repository.dart';

class NetworkLinkMonitorReport {
  const NetworkLinkMonitorReport({required this.checked, required this.unsupported});
  final List<NetworkLinkProbeSnapshot> checked;
  final List<String> unsupported;
}

/// Runs explicitly registered protocol probes; missing drivers are not
/// converted into fake offline readings.
class NetworkLinkMonitor {
  NetworkLinkMonitor({required this.repository, required this.registry});
  final NetworkLinkRepository repository;
  final NetworkLinkProbeRegistry registry;

  Future<NetworkLinkMonitorReport> inspectAll(AuthenticatedUser actor) async {
    final links = await repository.listLinks(actor);
    final checked = <NetworkLinkProbeSnapshot>[];
    final unsupported = <String>[];
    for (final link in links) {
      final probe = registry.resolve(link.probeProtocol);
      if (probe == null) {
        unsupported.add(link.stableKey + ': لا يوجد مجس مدعوم للبروتوكول ' + link.probeProtocol + '.');
        continue;
      }
      try {
        final snapshot = await probe.inspect(link);
        if (snapshot.linkStableKey != link.stableKey) {
          throw StateError('المجس أعاد معرف خط ربط مختلفاً.');
        }
        await repository.saveSnapshot(actor, snapshot);
        checked.add(snapshot);
      } catch (error) {
        unsupported.add(link.stableKey + ': تعذر تنفيذ المجس: $error');
      }
    }
    return NetworkLinkMonitorReport(
      checked: List.unmodifiable(checked),
      unsupported: List.unmodifiable(unsupported),
    );
  }
}
