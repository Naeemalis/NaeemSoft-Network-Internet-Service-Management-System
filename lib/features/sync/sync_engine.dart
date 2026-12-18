import 'dart:convert';
import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import '../../data/local/app_database.dart';

class SyncEvent {
  const SyncEvent({
    required this.eventId,
    required this.entityType,
    required this.entityId,
    required this.operation,
    required this.payload,
    required this.createdAt,
  });

  final String eventId;
  final String entityType;
  final String entityId;
  final String operation;
  final Map<String, Object?> payload;
  final DateTime createdAt;

  Map<String, Object?> toJson() => {
    'event_id': eventId,
    'entity_type': entityType,
    'entity_id': entityId,
    'operation': operation,
    'payload': payload,
    'created_at': createdAt.toUtc().toIso8601String(),
  };
}

/// Transport contract. Implementations must authenticate peers and encrypt
/// traffic; the local queue never assumes a peer exists or is reachable.
abstract interface class SyncTransport {
  Future<List<SyncEvent>> exchange({
    required String peerId,
    required List<SyncEvent> outgoing,
    required String? lastReceivedEventId,
  });
}

class SyncQueueRepository {
  SyncQueueRepository({AppDatabase? database})
      : _database = database ?? AppDatabase.instance;

  final AppDatabase _database;

  Future<String> enqueue({
    required String entityType,
    required String entityId,
    required String operation,
    required Map<String, Object?> payload,
  }) async {
    if (entityType.trim().isEmpty || entityId.trim().isEmpty ||
        !{'upsert', 'delete'}.contains(operation)) {
      throw ArgumentError('بيانات حدث المزامنة غير صحيحة.');
    }
    final now = DateTime.now().toUtc();
    final random = math.Random.secure();
    final eventId = 'evt_${List<int>.generate(16, (_) => random.nextInt(256)).map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';
    final db = await _database.database;
    await db.insert('sync_outbox', {
      'event_id': eventId,
      'entity_type': entityType,
      'entity_id': entityId,
      'operation': operation,
      'payload_json': jsonEncode(payload),
      'created_at': now.toIso8601String(),
    });
    return eventId;
  }

  Future<List<SyncEvent>> pending({int limit = 100}) async {
    if (limit < 1 || limit > 500) throw ArgumentError('حجم الدفعة يجب أن يكون بين 1 و500.');
    final db = await _database.database;
    final rows = await db.query('sync_outbox',
      where: 'delivered_at IS NULL',
      orderBy: 'created_at ASC', limit: limit);
    return rows.map((row) => SyncEvent(
      eventId: row['event_id'] as String,
      entityType: row['entity_type'] as String,
      entityId: row['entity_id'] as String,
      operation: row['operation'] as String,
      payload: (jsonDecode(row['payload_json'] as String) as Map)
          .cast<String, Object?>(),
      createdAt: DateTime.parse(row['created_at'] as String),
    )).toList(growable: false);
  }

  Future<void> markDelivered(Iterable<String> eventIds) async {
    final ids = eventIds.toList(growable: false);
    if (ids.isEmpty) return;
    final db = await _database.database;
    await db.transaction((txn) async {
      final now = DateTime.now().toUtc().toIso8601String();
      for (final id in ids) {
        await txn.update('sync_outbox', {
          'delivered_at': now,
          'last_error': null,
        }, where: 'event_id=? AND delivered_at IS NULL', whereArgs: [id]);
      }
    });
  }

  Future<void> recordFailure(Iterable<String> eventIds, String error) async {
    final ids = eventIds.toList(growable: false);
    if (ids.isEmpty) return;
    final db = await _database.database;
    await db.transaction((txn) async {
      for (final id in ids) {
        await txn.rawUpdate('''
          UPDATE sync_outbox
          SET attempts=attempts+1, last_error=?
          WHERE event_id=? AND delivered_at IS NULL
        ''', [error, id]);
      }
    });
  }

  Future<void> saveCursor({
    required String peerId,
    required String? lastReceivedEventId,
  }) async {
    final db = await _database.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.insert('sync_cursors', {
      'peer_id': peerId,
      'last_received_event_id': lastReceivedEventId,
      'last_success_at': now,
      'updated_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> recordConflict({
    required SyncEvent remote,
    required Map<String, Object?> localPayload,
  }) async {
    final db = await _database.database;
    await db.insert('sync_conflicts', {
      'event_id': remote.eventId,
      'entity_type': remote.entityType,
      'entity_id': remote.entityId,
      'local_payload_json': jsonEncode(localPayload),
      'remote_payload_json': jsonEncode(remote.payload),
      'detected_at': DateTime.now().toUtc().toIso8601String(),
    });
  }
}

/// Deliberately does not apply remote payloads to business tables yet. A
/// domain-specific conflict policy is required before remote writes are safe.
class SyncEngine {
  SyncEngine(this.queue, this.transport);
  final SyncQueueRepository queue;
  final SyncTransport transport;

  Future<int> pushOnly({required String peerId}) async {
    final batch = await queue.pending();
    if (batch.isEmpty) return 0;
    try {
      final acknowledged = await transport.exchange(
        peerId: peerId,
        outgoing: batch,
        lastReceivedEventId: null,
      );
      final sentIds = batch.map((e) => e.eventId).toSet();
      final ackIds = acknowledged.map((e) => e.eventId).toSet();
      if (!sentIds.containsAll(ackIds)) {
        throw StateError('أعاد الطرف المقابل إقرارًا لأحداث لم نرسلها.');
      }
      await queue.markDelivered(ackIds);
      return ackIds.length;
    } catch (error) {
      await queue.recordFailure(batch.map((e) => e.eventId), error.toString());
      rethrow;
    }
  }
}
