import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../data/local/app_database.dart';
import '../auth/auth_repository.dart';

class DiscoveredNetworkEndpoint {
  const DiscoveredNetworkEndpoint({
    required this.address,
    required this.openPorts,
    required this.latencyMs,
  });
  final String address;
  final List<int> openPorts;
  final double latencyMs;
}

class NetworkDiscoveryReport {
  const NetworkDiscoveryReport({
    required this.scannedAddresses,
    required this.discovered,
    required this.updatedExisting,
  });
  final int scannedAddresses;
  final List<DiscoveredNetworkEndpoint> discovered;
  final int updatedExisting;
}

/// Read-only, explicitly scoped IPv4 discovery. It never scans the public
/// Internet and deliberately limits a scan to one /24 or smaller subnet.
class NetworkSubnetDiscovery {
  NetworkSubnetDiscovery({AppDatabase? database})
      : _database = database ?? AppDatabase.instance;
  final AppDatabase _database;

  static const _ports = <int>[443, 80, 22, 8291, 8729, 8728, 8080];
  static const _concurrency = 16;

  static List<String> expandCidr(String cidr) {
    final range = _parseCidr(cidr);
    return List.unmodifiable([
      for (var address = range.firstHost; address <= range.lastHost; address++)
        _formatIpv4(address),
    ]);
  }

  Future<NetworkDiscoveryReport> discover({
    required AuthenticatedUser actor,
    required String cidr,
  }) async {
    if (actor.roleKey != 'system_manager' ||
        !actor.can('network.devices.configure')) {
      throw StateError('يُسمح لمدير النظام المخوّل فقط باكتشاف الشبكة.');
    }
    final hosts = expandCidr(cidr);
    final found = <DiscoveredNetworkEndpoint>[];
    for (var start = 0; start < hosts.length; start += _concurrency) {
      final end = start + _concurrency < hosts.length
          ? start + _concurrency : hosts.length;
      final batch = await Future.wait(hosts.sublist(start, end).map(_probeHost));
      found.addAll(batch.whereType<DiscoveredNetworkEndpoint>());
    }

    final db = await _database.database;
    var updated = 0;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      for (final endpoint in found) {
        final existing = await txn.query('network_devices',
          columns: ['stable_key'],
          where: 'management_address=?', whereArgs: [endpoint.address], limit: 1);
        if (existing.isNotEmpty) {
          await txn.update('network_devices', {
            'status': 'reachable', 'last_seen_at': now, 'updated_at': now,
          }, where: 'stable_key=?', whereArgs: [existing.first['stable_key']]);
          updated++;
          continue;
        }
        final stableKey = 'discovered-ip-\${endpoint.address.replaceAll('.', '-')}';
        await txn.insert('network_devices', {
          'stable_key': stableKey,
          'display_name': 'جهاز مكتشف \${endpoint.address}',
          'vendor': 'غير معروف',
          'model': 'غير معروف',
          'device_type': 'unknown',
          'management_address': endpoint.address,
          'discovery_method': 'automatic',
          'status': 'reachable',
          'last_seen_at': now,
          'created_at': now,
          'updated_at': now,
        });
      }
      await txn.insert('audit_log', {
        'actor_user_id': actor.id,
        'action_key': 'network.subnet.discovery.completed',
        'target_type': 'network_subnet',
        'target_id': cidr.trim(),
        'details_json': jsonEncode({
          'scanned_addresses': hosts.length,
          'discovered_count': found.length,
          'updated_existing_count': updated,
        }),
        'occurred_at': now,
      });
    });
    return NetworkDiscoveryReport(
      scannedAddresses: hosts.length,
      discovered: List.unmodifiable(found),
      updatedExisting: updated,
    );
  }

  Future<DiscoveredNetworkEndpoint?> _probeHost(String address) async {
    final ip = InternetAddress.tryParse(address);
    if (ip == null) return null;
    for (final port in _ports) {
      final watch = Stopwatch()..start();
      Socket? socket;
      try {
        socket = await Socket.connect(ip, port,
          timeout: const Duration(milliseconds: 250));
        watch.stop();
        return DiscoveredNetworkEndpoint(
          address: address, openPorts: List.unmodifiable([port]),
          latencyMs: watch.elapsedMicroseconds / 1000,
        );
      } on SocketException {
        // Continue with the next management port.
      } on TimeoutException {
        // Continue; filtered ports are common on managed devices.
      } finally {
        socket?.destroy();
      }
    }
    return null;
  }

  static _Ipv4Range _parseCidr(String value) {
    final parts = value.trim().split('/');
    if (parts.length != 2) {
      throw ArgumentError('أدخل نطاق IPv4 بصيغة مثل 192.168.1.0/24.');
    }
    final ip = InternetAddress.tryParse(parts[0]);
    final prefix = int.tryParse(parts[1]);
    if (ip == null || ip.type != InternetAddressType.IPv4 ||
        prefix == null || prefix < 24 || prefix > 30) {
      throw ArgumentError('النطاق المسموح IPv4 من /24 إلى /30 فقط.');
    }
    final octets = ip.address.split('.').map(int.parse).toList();
    final value32 = (octets[0] << 24) | (octets[1] << 16) |
        (octets[2] << 8) | octets[3];
    final mask = (0xffffffff << (32 - prefix)) & 0xffffffff;
    final network = value32 & mask;
    final broadcast = network | (~mask & 0xffffffff);
    final count = broadcast - network - 1;
    if (count < 1 || count > 254) {
      throw ArgumentError('عدد العناوين خارج الحد المسموح للاكتشاف.');
    }
    return _Ipv4Range(network + 1, broadcast - 1);
  }

  static String _formatIpv4(int value) => [
    (value >> 24) & 255, (value >> 16) & 255,
    (value >> 8) & 255, value & 255,
  ].join('.');
}

class _Ipv4Range {
  const _Ipv4Range(this.firstHost, this.lastHost);
  final int firstHost;
  final int lastHost;
}
