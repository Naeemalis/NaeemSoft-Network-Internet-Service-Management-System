import 'package:sqflite/sqflite.dart';

import '../../data/local/app_database.dart';
import '../auth/auth_repository.dart';

class NetworkTopologyRepository {
  NetworkTopologyRepository({AppDatabase? database})
      : _database = database ?? AppDatabase.instance;

  final AppDatabase _database;

  Future<List<Map<String, Object?>>> listDevices(
      AuthenticatedUser actor) async {
    _requireView(actor);
    final db = await _database.database;
    return db.query('network_devices',
        orderBy: 'parent_stable_key, device_type, display_name');
  }

  Future<void> updateDeviceIdentity({
    required AuthenticatedUser actor,
    required String stableKey,
    required String displayName,
    required String vendor,
    required String model,
    required String deviceType,
  }) async {
    _requireConfigure(actor);
    const allowedTypes = {
      'router', 'access_point', 'wireless_bridge', 'repeater',
      'cpe', 'switch', 'server', 'unknown',
    };
    if (!allowedTypes.contains(deviceType) ||
        displayName.trim().isEmpty || vendor.trim().isEmpty ||
        model.trim().isEmpty) {
      throw ArgumentError('أدخل اسم الجهاز والشركة والموديل ونوعًا صحيحًا.');
    }
    final db = await _database.database;
    final changed = await db.update('network_devices', {
      'display_name': displayName.trim(),
      'vendor': vendor.trim(),
      'model': model.trim(),
      'device_type': deviceType,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, where: 'stable_key=?', whereArgs: [stableKey]);
    if (changed != 1) throw StateError('الجهاز غير موجود.');
  }

  /// Assigns the immediate upstream parent in a multi-hop topology.
  /// Cycle detection prevents invalid loops in the managed tree.
  Future<void> setParent({
    required AuthenticatedUser actor,
    required String childStableKey,
    String? parentStableKey,
  }) async {
    _requireConfigure(actor);
    if (parentStableKey == childStableKey) {
      throw ArgumentError('لا يمكن أن يكون الجهاز أبًا لنفسه.');
    }
    final db = await _database.database;
    await db.transaction((txn) async {
      final child = await _find(txn, childStableKey);
      if (child == null) throw StateError('الجهاز التابع غير موجود.');
      if (parentStableKey != null) {
        final parent = await _find(txn, parentStableKey);
        if (parent == null) throw StateError('الجهاز الأعلى غير موجود.');
        var cursor = parentStableKey;
        final visited = <String>{};
        while (cursor.isNotEmpty) {
          if (cursor == childStableKey || !visited.add(cursor)) {
            throw StateError('هذا الربط سيُنشئ حلقة في طوبولوجيا الشبكة.');
          }
          final row = await _find(txn, cursor);
          cursor = (row?['parent_stable_key'] as String?) ?? '';
        }
      }
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update('network_devices', {
        'parent_stable_key': parentStableKey,
        'updated_at': now,
      }, where: 'stable_key=?', whereArgs: [childStableKey]);
      await txn.insert('audit_log', {
        'actor_user_id': actor.id,
        'action_key': 'network.topology.parent_changed',
        'target_type': 'network_device',
        'target_id': childStableKey,
        'details_json': '{"parent_stable_key":${parentStableKey == null ? 'null' : '"$parentStableKey"'}}',
        'occurred_at': now,
      });
    });
  }

  Future<Map<String, Object?>?> _find(
      Transaction txn, String stableKey) async {
    final rows = await txn.query('network_devices',
        where: 'stable_key=?', whereArgs: [stableKey], limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  void _requireView(AuthenticatedUser actor) {
    if (!actor.can('network.devices.view') &&
        !actor.can('network.devices.configure')) {
      throw StateError('ليست لديك صلاحية عرض أجهزة الشبكة.');
    }
  }

  void _requireConfigure(AuthenticatedUser actor) {
    if (actor.roleKey != 'system_manager' ||
        !actor.can('network.devices.configure')) {
      throw StateError('ليست لديك صلاحية تعديل طوبولوجيا الشبكة.');
    }
  }
}
