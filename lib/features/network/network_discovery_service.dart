import 'dart:async';
import 'dart:io';

import '../../data/local/app_database.dart';
import '../auth/auth_repository.dart';

class DiscoveredEndpoint {
  const DiscoveredEndpoint({
    required this.address,
    required this.openPorts,
    required this.checkedAt,
  });

  final String address;
  final List<int> openPorts;
  final DateTime checkedAt;
}

/// Bounded, manager-initiated discovery for a private IPv4 CIDR range.
/// It records reachable management endpoints as unknown devices; it does not
/// guess vendor, model, role, wireless topology or customer counts.
class NetworkDiscoveryService {
  NetworkDiscoveryService({AppDatabase? database})
      : _database = database ?? AppDatabase.instance;

  final AppDatabase _database;

  static const _managementPorts = <int>[22, 80, 443, 8291, 8728, 8729, 8080];
  static const _maxHosts = 256;

  Future<List<DiscoveredEndpoint>> discoverPrivateIpv4Cidr({
    required AuthenticatedUser actor,
    required String cidr,
    Duration timeout = const Duration(milliseconds: 450),
  }) async {
    if (actor.roleKey != 'system_manager' ||
        !actor.can('network.devices.discover')) {
      throw StateError('ليست لديك صلاحية اكتشاف أجهزة الشبكة.');
    }
    final range = _parseCidr(cidr);
    final hosts = range.$2 - range.$1 + 1;
    if (hosts < 1 || hosts > _maxHosts) {
      throw ArgumentError('نطاق الفحص يجب ألا يتجاوز 256 عنوان IPv4.');
    }

    final results = <DiscoveredEndpoint>[];
    const batchSize = 12;
    for (var offset = 0; offset < hosts; offset += batchSize) {
      final end = (offset + batchSize < hosts) ? offset + batchSize : hosts;
      final batch = <Future<DiscoveredEndpoint?>>[];
      for (var i = offset; i < end; i++) {
        final address = _intToIpv4(range.$1 + i);
        batch.add(_probeHost(address, timeout));
      }
      final found = await Future.wait(batch);
      results.addAll(found.whereType<DiscoveredEndpoint>());
    }
    await _persistCandidates(results);
    return results;
  }

  Future<DiscoveredEndpoint?> _probeHost(
      String address, Duration timeout) async {
    final openPorts = <int>[];
    await Future.wait(_managementPorts.map((port) async {
      Socket? socket;
      try {
        socket = await Socket.connect(address, port, timeout: timeout);
        openPorts.add(port);
      } on SocketException {
        // Closed or unreachable port: not evidence that the host is absent.
      } on TimeoutException {
        // Keep scanning the remaining management ports.
      } finally {
        socket?.destroy();
      }
    }));
    if (openPorts.isEmpty) return null;
    openPorts.sort();
    return DiscoveredEndpoint(
      address: address,
      openPorts: openPorts,
      checkedAt: DateTime.now().toUtc(),
    );
  }

  Future<void> _persistCandidates(List<DiscoveredEndpoint> endpoints) async {
    if (endpoints.isEmpty) return;
    final db = await _database.database;
    await db.transaction((txn) async {
      for (final endpoint in endpoints) {
        for (final port in endpoint.openPorts) {
          final stableKey = 'discovered_${endpoint.address}_$port';
          final now = endpoint.checkedAt.toIso8601String();
          final existing = await txn.query('network_devices',
              where: 'stable_key=?', whereArgs: [stableKey], limit: 1);
          if (existing.isEmpty) {
            await txn.insert('network_devices', {
              'stable_key': stableKey,
              'display_name': 'عنوان إدارة مكتشف: ${endpoint.address}:$port',
              'device_type': 'unknown',
              'management_address': endpoint.address,
              'discovery_method': 'bounded_tcp_scan',
              'status': 'reachable',
              'last_seen_at': now,
              'created_at': now,
              'updated_at': now,
            });
          } else {
            await txn.update('network_devices', {
              'status': 'reachable',
              'last_seen_at': now,
              'updated_at': now,
            }, where: 'stable_key=?', whereArgs: [stableKey]);
          }
        }
      }
    });
  }

  (int, int) _parseCidr(String value) {
    final parts = value.trim().split('/');
    if (parts.length != 2) {
      throw ArgumentError('أدخل النطاق بصيغة IPv4/CIDR مثل 192.168.1.0/24');
    }
    final address = InternetAddress.tryParse(parts[0]);
    final prefix = int.tryParse(parts[1]);
    if (address == null || address.type != InternetAddressType.IPv4 ||
        prefix == null || prefix < 16 || prefix > 30) {
      throw ArgumentError('يسمح بنطاق IPv4 خاص من /16 إلى /30.');
    }
    final bytes = address.rawAddress;
    final isPrivate = bytes[0] == 10 ||
        (bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31) ||
        (bytes[0] == 192 && bytes[1] == 168);
    if (!isPrivate) {
      throw ArgumentError('الاكتشاف مسموح فقط لعناوين IPv4 الخاصة (10/8 أو 172.16/12 أو 192.168/16).');
    }
    final ip = (bytes[0] << 24) | (bytes[1] << 16) |
        (bytes[2] << 8) | bytes[3];
    final mask = (0xffffffff << (32 - prefix)) & 0xffffffff;
    final network = ip & mask;
    final broadcast = network | (~mask & 0xffffffff);
    if (prefix <= 30) return (network + 1, broadcast - 1);
    return (network, broadcast);
  }

  String _intToIpv4(int value) =>
      '${(value >> 24) & 255}.${(value >> 16) & 255}.${(value >> 8) & 255}.${value & 255}';
}
