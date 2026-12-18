import 'dart:async';
import 'dart:io';

import 'package:sqflite/sqflite.dart';

import '../../data/local/app_database.dart';
import '../auth/auth_repository.dart';

class DeviceMonitorResult {
  const DeviceMonitorResult({
    required this.stableKey,
    required this.address,
    required this.reachable,
    required this.checkedAt,
    this.latencyMs,
    this.respondingPort,
    this.detail,
  });

  final String stableKey;
  final String address;
  final bool reachable;
  final DateTime checkedAt;
  final int? latencyMs;
  final int? respondingPort;
  final String? detail;
}

/// Performs read-only TCP reachability checks against configured management
/// addresses. A failed probe means "not reachable from this phone", not proof
/// that the physical device is powered off.
class NetworkDeviceMonitor {
  NetworkDeviceMonitor({AppDatabase? database})
      : _database = database ?? AppDatabase.instance;

  final AppDatabase _database;
  static const _ports = <int>[443, 80, 22, 8291, 8729, 8728, 8080];

  Future<List<DeviceMonitorResult>> checkAll(AuthenticatedUser actor) async {
    if (actor.roleKey != 'system_manager' ||
        (!actor.can('network.devices.view') &&
         !actor.can('network.devices.configure'))) {
      throw StateError('ليست لديك صلاحية مراقبة أجهزة الشبكة.');
    }
    final db = await _database.database;
    final devices = await db.query('network_devices',
      columns: ['stable_key', 'management_address'],
      orderBy: 'stable_key');
    final results = <DeviceMonitorResult>[];
    const batchSize = 8;
    for (var start = 0; start < devices.length; start += batchSize) {
      final end = (start + batchSize < devices.length)
          ? start + batchSize : devices.length;
      final batch = await Future.wait(devices.sublist(start, end).map((device) async {
        final key = device['stable_key'] as String;
        final address = (device['management_address'] as String?)?.trim() ?? '';
        if (address.isEmpty) {
          return DeviceMonitorResult(
            stableKey: key, address: '', reachable: false,
            checkedAt: DateTime.now().toUtc(),
            detail: 'لا يوجد عنوان إدارة مسجل لهذا الجهاز.',
          );
        }
        return _probe(key, address);
      }));
      results.addAll(batch);
    }
    await db.transaction((txn) async {
      for (final result in results) {
        final values = <String, Object?>{
          'status': result.address.isEmpty
              ? 'unknown'
              : result.reachable ? 'reachable' : 'unreachable',
          'updated_at': result.checkedAt.toIso8601String(),
        };
        if (result.reachable) {
          values['last_seen_at'] = result.checkedAt.toIso8601String();
        }
        await txn.update('network_devices', values,
          where: 'stable_key=?', whereArgs: [result.stableKey]);
      }
    });
    return results;
  }

  Future<DeviceMonitorResult> _probe(String key, String address) async {
    final parsed = InternetAddress.tryParse(address);
    if (parsed == null) {
      return DeviceMonitorResult(
        stableKey: key, address: address, reachable: false,
        checkedAt: DateTime.now().toUtc(),
        detail: 'عنوان الإدارة ليس عنوان IP صالحًا؛ لم يتم إجراء اتصال.',
      );
    }
    for (final port in _ports) {
      final watch = Stopwatch()..start();
      Socket? socket;
      try {
        socket = await Socket.connect(parsed, port,
          timeout: const Duration(milliseconds: 900));
        watch.stop();
        return DeviceMonitorResult(
          stableKey: key, address: address, reachable: true,
          checkedAt: DateTime.now().toUtc(),
          latencyMs: watch.elapsedMilliseconds,
          respondingPort: port,
        );
      } on SocketException {
        // Try the next configured management port.
      } on TimeoutException {
        // A filtered port is not a response; continue with other ports.
      } finally {
        socket?.destroy();
      }
    }
    return DeviceMonitorResult(
      stableKey: key, address: address, reachable: false,
      checkedAt: DateTime.now().toUtc(),
      detail: 'لم يستجب أي منفذ إدارة مفحوص من هذا الهاتف.',
    );
  }
}
