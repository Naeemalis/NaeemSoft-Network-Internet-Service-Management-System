import 'dart:convert';
import '../../data/local/app_database.dart';
import '../auth/auth_repository.dart';
import 'network_link_probe.dart';

class NetworkLinkRepository {
  NetworkLinkRepository({AppDatabase? database}) : _database = database ?? AppDatabase.instance;
  final AppDatabase _database;

  Future<List<NetworkLink>> listLinks(AuthenticatedUser actor) async {
    _requireView(actor);
    final db = await _database.database;
    final rows = await db.query('network_links', orderBy: 'source_device_key, target_device_key');
    return rows.map(_fromRow).toList(growable: false);
  }

  Future<void> saveLink({required AuthenticatedUser actor, required NetworkLink link}) async {
    _requireConfigure(actor);
    if (link.stableKey.trim().isEmpty || link.sourceDeviceKey == link.targetDeviceKey ||
        link.sourceDeviceKey.trim().isEmpty || link.targetDeviceKey.trim().isEmpty ||
        link.linkType.trim().isEmpty || link.probeProtocol.trim().isEmpty) {
      throw ArgumentError('بيانات خط الربط غير مكتملة أو غير صحيحة.');
    }
    final db = await _database.database;
    final devices = await db.query('network_devices', columns: ['stable_key'],
      where: 'stable_key IN (?, ?)', whereArgs: [link.sourceDeviceKey, link.targetDeviceKey]);
    if (devices.length != 2) throw StateError('يجب تسجيل جهازي طرفي خط الربط أولاً.');
    final now = DateTime.now().toUtc().toIso8601String();
    final linkValues = <String, Object?>{
      'stable_key': link.stableKey.trim(), 'source_device_key': link.sourceDeviceKey,
      'target_device_key': link.targetDeviceKey, 'link_type': link.linkType.trim(),
      'probe_protocol': link.probeProtocol.trim().toLowerCase(),
      'management_address': link.managementAddress?.trim(),
      'interface_name': link.interfaceName?.trim(), 'updated_at': now,
    };
    final existing = await db.update('network_links', linkValues,
        where: 'stable_key=?', whereArgs: [link.stableKey.trim()]);
    if (existing == 0) {
      linkValues['created_at'] = now;
      linkValues['status'] = 'unknown';
      await db.insert('network_links', linkValues);
    }
    await db.insert('audit_log', {
      'actor_user_id': actor.id, 'action_key': 'network.link.saved',
      'target_type': 'network_link', 'target_id': link.stableKey,
      'details_json': jsonEncode({'source': link.sourceDeviceKey, 'target': link.targetDeviceKey}),
      'occurred_at': now,
    });
  }

  Future<void> saveSnapshot(AuthenticatedUser actor, NetworkLinkProbeSnapshot snapshot) async {
    _requireView(actor);
    final db = await _database.database;
    await db.transaction((txn) async {
      final changed = await txn.update('network_links', {
        'status': snapshot.reachable ? 'reachable' : 'unreachable',
        'last_probe_at': snapshot.observedAt.toUtc().toIso8601String(),
        if (snapshot.reachable) 'last_seen_at': snapshot.observedAt.toUtc().toIso8601String(),
        'updated_at': snapshot.observedAt.toUtc().toIso8601String(),
      }, where: 'stable_key=?', whereArgs: [snapshot.linkStableKey]);
      if (changed != 1) throw StateError('خط الربط غير موجود.');
      await txn.insert('network_link_samples', {
        'link_stable_key': snapshot.linkStableKey,
        'observed_at': snapshot.observedAt.toUtc().toIso8601String(),
        'reachable': snapshot.reachable ? 1 : 0,
        'latency_ms': snapshot.latencyMs, 'packet_loss_percent': snapshot.packetLossPercent,
        'jitter_ms': snapshot.jitterMs, 'rssi_dbm': snapshot.rssiDbm, 'snr_db': snapshot.snrDb,
        'tx_rate_bps': snapshot.txRateBps, 'rx_rate_bps': snapshot.rxRateBps,
        'tx_bytes': snapshot.txBytes, 'rx_bytes': snapshot.rxBytes,
        'interface_state': snapshot.interfaceState, 'detail': snapshot.detail,
      });
    });
  }

  Future<List<Map<String, Object?>>> recentSamples(AuthenticatedUser actor, String linkStableKey,
      {int limit = 100}) async {
    _requireView(actor);
    if (limit < 1 || limit > 1000) throw ArgumentError.value(limit, 'limit', 'يجب أن يكون بين 1 و1000.');
    final db = await _database.database;
    return db.query('network_link_samples', where: 'link_stable_key=?',
      whereArgs: [linkStableKey], orderBy: 'observed_at DESC', limit: limit);
  }

  NetworkLink _fromRow(Map<String, Object?> row) => NetworkLink(
    stableKey: row['stable_key'] as String,
    sourceDeviceKey: row['source_device_key'] as String,
    targetDeviceKey: row['target_device_key'] as String,
    linkType: row['link_type'] as String,
    probeProtocol: row['probe_protocol'] as String,
    managementAddress: row['management_address'] as String?,
    interfaceName: row['interface_name'] as String?,
    status: row['status'] as String? ?? 'unknown',
    lastProbeAt: row['last_probe_at'] as String?,
    lastSeenAt: row['last_seen_at'] as String?,
  );

  void _requireView(AuthenticatedUser actor) {
    if (actor.roleKey != 'system_manager' ||
        (!actor.can('network.devices.view') && !actor.can('network.devices.configure'))) {
      throw StateError('ليست لديك صلاحية مراقبة خطوط الشبكة.');
    }
  }
  void _requireConfigure(AuthenticatedUser actor) {
    if (actor.roleKey != 'system_manager' || !actor.can('network.devices.configure')) {
      throw StateError('ليست لديك صلاحية إعداد خطوط الشبكة.');
    }
  }
}
