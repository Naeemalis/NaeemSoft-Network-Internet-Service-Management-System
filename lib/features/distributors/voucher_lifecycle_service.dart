import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../data/local/app_database.dart';
import 'voucher_credential_store.dart';
import '../../network/adapters/router_voucher_adapter.dart';

/// Coordinates voucher provisioning, first-login activation and enforcement.
/// The caller must obtain a real adapter for the selected router profile.
/// No local state is treated as proof of a router-side operation.
class VoucherLifecycleService {
  VoucherLifecycleService({
    AppDatabase? database,
    VoucherCredentialStore? credentialStore,
  }) : _database = database ?? AppDatabase.instance,
       _credentials = credentialStore ?? VoucherCredentialStore();

  final AppDatabase _database;
  final VoucherCredentialStore _credentials;

  Future<void> provision({
    required int voucherId,
    required String routerStableKey,
    required String authenticationMethod,
    required RouterVoucherAdapter adapter,
  }) async {
    if (!{'hotspot', 'pppoe'}.contains(authenticationMethod)) {
      throw ArgumentError('طريقة المصادقة غير مدعومة.');
    }
    final db = await _database.database;
    final rows = await db.rawQuery('''
      SELECT v.*, p.data_mb, p.duration_minutes, p.validity_days
      FROM vouchers v JOIN voucher_packages p ON p.id=v.package_id
      WHERE v.id=? LIMIT 1
    ''', [voucherId]);
    if (rows.isEmpty) throw StateError('الكرت غير موجود.');
    final card = rows.first;
    if (card['status'] != 'sold') {
      throw StateError('يجب بيع الكرت قبل تجهيزه للعميل.');
    }
    if (card['enforcement_status'] == 'provisioned' ||
        card['enforcement_status'] == 'active') {
      throw StateError('تم تجهيز هذا الكرت على الراوتر مسبقاً.');
    }
    final capabilities = await adapter.readCapabilities();
    if (!capabilities.createCredentials ||
        (authenticationMethod == 'hotspot' && !capabilities.hotspot) ||
        (authenticationMethod == 'pppoe' && !capabilities.pppoe)) {
      throw UnsupportedError('هذا الموديل أو إصدار البرنامج الثابت لا يدعم عملية المصادقة المطلوبة.');
    }
    final password = await _credentials.revealPassword(
      username: card['username'] as String,
      encryptedPassword: card['encrypted_password'] as String,
      nonce: card['encryption_nonce'] as String,
      mac: card['encryption_mac'] as String,
    );
    final result = await adapter.provisionVoucher(
      username: card['username'] as String,
      password: password,
      authenticationMethod: authenticationMethod,
      dataLimitBytes: (card['data_mb'] as int) * 1024 * 1024,
      usageTimeSeconds: (card['duration_minutes'] as int) * 60,
      validityDays: card['validity_days'] as int,
    );
    if (!result.confirmed || (result.routerVoucherId ?? '').isEmpty) {
      throw StateError(result.message ?? 'لم يؤكد الراوتر إنشاء حساب الكرت.');
    }
    final now = DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      final current = await txn.query('vouchers',
        columns: ['enforcement_status'],
        where: 'id=?', whereArgs: [voucherId], limit: 1);
      if (current.isEmpty || current.first['enforcement_status'] == 'provisioned' ||
          current.first['enforcement_status'] == 'active') {
        throw StateError('تغيرت حالة الكرت أثناء التجهيز؛ راجع حسابه على الراوتر.');
      }
      await txn.update('vouchers', {
        'router_stable_key': routerStableKey,
        'router_voucher_id': result.routerVoucherId,
        'authentication_method': authenticationMethod,
        'enforcement_status': 'provisioned',
      }, where: 'id=?', whereArgs: [voucherId]);
      await txn.insert('audit_log', {
        'action_key': 'voucher.router_provisioned',
        'target_type': 'voucher',
        'target_id': voucherId.toString(),
        'details_json': jsonEncode({
          'router_stable_key': routerStableKey,
          'authentication_method': authenticationMethod,
        }),
        'occurred_at': now,
      });
    });
  }

  /// Call only from a verified successful authentication event received from
  /// the configured router/authentication server, never from a client UI.
  Future<void> recordFirstSuccessfulLogin({
    required String username,
    required String routerStableKey,
    required bool authenticationConfirmedByRouter,
  }) async {
    if (!authenticationConfirmedByRouter) {
      throw StateError('لا يمكن تفعيل الكرت دون تأكيد المصادقة من الراوتر.');
    }
    final db = await _database.database;
    final rows = await db.rawQuery('''
      SELECT v.id, v.status, v.activated_at, v.router_stable_key,
        p.validity_days
      FROM vouchers v JOIN voucher_packages p ON p.id=v.package_id
      WHERE v.username=? COLLATE NOCASE LIMIT 1
    ''', [username]);
    if (rows.isEmpty) throw StateError('لا يوجد كرت بهذا الاسم.');
    final card = rows.first;
    if (card['status'] != 'sold' ||
        card['router_stable_key'] != routerStableKey) {
      throw StateError('الكرت غير مباع أو لا يتبع جهاز المصادقة هذا.');
    }
    if (card['activated_at'] != null) return;
    final now = DateTime.now().toUtc();
    final expiry = now.add(Duration(days: card['validity_days'] as int));
    await db.update('vouchers', {
      'activated_at': now.toIso8601String(),
      'expires_at': expiry.toIso8601String(),
      'enforcement_status': 'active',
      'last_usage_at': now.toIso8601String(),
    }, where: 'id=? AND activated_at IS NULL', whereArgs: [card['id']]);
  }

  /// Reconcile counters from the router. A card is disabled only after the
  /// router confirms the action; timeout or stale data remains unconfirmed.
  Future<void> reconcileAndEnforce({
    required int voucherId,
    required RouterVoucherAdapter adapter,
  }) async {
    final db = await _database.database;
    final rows = await db.rawQuery('''
      SELECT v.*, p.data_mb, p.duration_minutes
      FROM vouchers v JOIN voucher_packages p ON p.id=v.package_id
      WHERE v.id=? LIMIT 1
    ''', [voucherId]);
    if (rows.isEmpty) throw StateError('الكرت غير موجود.');
    final card = rows.first;
    if (card['activated_at'] == null ||
        card['router_voucher_id'] == null ||
        card['enforcement_status'] != 'active') {
      throw StateError('الكرت ليس مفعلاً على الراوتر.');
    }
    final snapshot = await adapter.readVoucherUsage(
      routerVoucherId: card['router_voucher_id'] as String);
    if (snapshot.observedAt.isAfter(DateTime.now().toUtc().add(const Duration(minutes: 1)))) {
      throw StateError('وقت قراءة الراوتر غير صالح.');
    }
    final usedBytes = (snapshot.downloadBytes ?? 0) + (snapshot.uploadBytes ?? 0);
    final usedSeconds = (card['used_seconds'] as int) +
        (snapshot.remainingSeconds == null
          ? 0
          : ((card['duration_minutes'] as int) * 60 -
              snapshot.remainingSeconds!).clamp(0, (card['duration_minutes'] as int) * 60));
    final dataLimit = (card['data_mb'] as int) * 1024 * 1024;
    final timeLimit = (card['duration_minutes'] as int) * 60;
    final expiry = DateTime.parse(card['expires_at'] as String);
    final exhausted = usedBytes >= dataLimit || usedSeconds >= timeLimit ||
        !DateTime.now().toUtc().isBefore(expiry);
    await db.update('vouchers', {
      'used_bytes': usedBytes,
      'used_seconds': usedSeconds,
      'last_usage_at': snapshot.observedAt.toUtc().toIso8601String(),
    }, where: 'id=?', whereArgs: [voucherId]);
    if (!exhausted) return;
    final capabilities = await adapter.readCapabilities();
    if (!capabilities.disableCredentials) {
      await db.update('vouchers', {'enforcement_status': 'limit_reached_unenforced'},
        where: 'id=?', whereArgs: [voucherId]);
      throw UnsupportedError('انتهت الباقة، لكن موصل هذا الراوتر لا يدعم الفصل الآلي.');
    }
    final result = await adapter.disableVoucher(
      routerVoucherId: card['router_voucher_id'] as String,
      reason: 'voucher_limit_or_expiry');
    if (!result.confirmed) {
      await db.update('vouchers', {'enforcement_status': 'disconnect_unconfirmed'},
        where: 'id=?', whereArgs: [voucherId]);
      throw StateError(result.message ?? 'لم يؤكد الراوتر فصل العميل.');
    }
    await db.update('vouchers', {
      'status': 'expired',
      'enforcement_status': 'disabled',
    }, where: 'id=?', whereArgs: [voucherId]);
  }
}
