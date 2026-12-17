import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'voucher_credential_store.dart';

import '../../data/local/app_database.dart';
import '../auth/auth_repository.dart';
import '../auth/password_hasher.dart';

class DistributorRecord {
  const DistributorRecord({
    required this.id, required this.userId, required this.businessName,
    required this.contactName, required this.phone, required this.status,
    required this.username, required this.address,
  });
  final int id;
  final int userId;
  final String businessName;
  final String contactName;
  final String phone;
  final String status;
  final String username;
  final String? address;
}

class VoucherPackageRecord {
  const VoucherPackageRecord({
    required this.id, required this.name, required this.dataMb,
    required this.durationMinutes, required this.validityDays,
    required this.priceMinor, required this.currencyCode,
  });
  final int id;
  final String name;
  final int dataMb;
  final int durationMinutes;
  final int validityDays;
  final int priceMinor;
  final String currencyCode;
}

class DistributorManagementRepository {
  DistributorManagementRepository({
    AppDatabase? database,
    PasswordHasher? passwordHasher,
    VoucherCredentialStore? credentialStore,
  }) : _database = database ?? AppDatabase.instance,
       _hasher = passwordHasher ?? PasswordHasher(),
       _credentialStore = credentialStore ?? VoucherCredentialStore();

  final AppDatabase _database;
  final PasswordHasher _hasher;
  final VoucherCredentialStore _credentialStore;

  void _requireManager(AuthenticatedUser actor, String permission) {
    if (actor.roleKey != 'system_manager' || !actor.can(permission)) {
      throw StateError('ليست لديك صلاحية تنفيذ هذه العملية.');
    }
  }

  void _requireDistributor(AuthenticatedUser actor) {
    if (actor.roleKey != 'distributor' ||
        !actor.can('distributors.requests.create')) {
      throw StateError('هذا الحساب غير مخول بطلب الكروت.');
    }
  }

  Future<int> createDistributor({
    required AuthenticatedUser actor,
    required String username,
    required String password,
    required String businessName,
    required String contactName,
    required String phone,
    String? address,
  }) async {
    _requireManager(actor, 'distributors.manage');
    final normalizedUsername = username.trim();
    if (normalizedUsername.length < 3 || password.length < 12 ||
        businessName.trim().isEmpty || contactName.trim().isEmpty ||
        phone.trim().isEmpty) {
      throw ArgumentError('أكمل بيانات الموزع، واسم الدخول (3 أحرف) وكلمة مرور (12 حرفاً).');
    }
    final db = await _database.database;
    final secret = await _hasher.hash(password);
    final now = DateTime.now().toUtc().toIso8601String();
    return db.transaction((txn) async {
      final userId = await txn.insert('users', {
        'username': normalizedUsername,
        'display_name': contactName.trim(),
        'password_hash': secret.hash,
        'password_salt': secret.salt,
        'role_key': 'distributor',
        'is_active': 0,
        'must_change_password': 0,
        'created_at': now,
        'updated_at': now,
      });
      await txn.insert('user_permissions', {
        'user_id': userId,
        'permission_key': 'distributors.requests.create',
        'is_allowed': 1,
      });
      final distributorId = await txn.insert('distributors', {
        'user_id': userId,
        'business_name': businessName.trim(),
        'contact_name': contactName.trim(),
        'phone': phone.trim(),
        'address': address?.trim(),
        'status': 'pending',
        'created_at': now,
        'updated_at': now,
      });
      await txn.insert('audit_log', {
        'actor_user_id': actor.id,
        'action_key': 'distributors.application_created',
        'target_type': 'distributor',
        'target_id': distributorId.toString(),
        'details_json': jsonEncode({'username': normalizedUsername}),
        'occurred_at': now,
      });
      return distributorId;
    });
  }

  Future<List<DistributorRecord>> listDistributors(AuthenticatedUser actor) async {
    _requireManager(actor, 'distributors.manage');
    final db = await _database.database;
    final rows = await db.rawQuery('''
      SELECT d.*, u.username FROM distributors d
      JOIN users u ON u.id = d.user_id
      ORDER BY CASE d.status WHEN 'pending' THEN 0 WHEN 'approved' THEN 1 ELSE 2 END,
      d.created_at DESC
    ''');
    return rows.map((r) => DistributorRecord(
      id: r['id'] as int,
      userId: r['user_id'] as int,
      businessName: r['business_name'] as String,
      contactName: r['contact_name'] as String,
      phone: r['phone'] as String,
      status: r['status'] as String,
      username: r['username'] as String,
      address: r['address'] as String?,
    )).toList();
  }

  Future<void> reviewDistributor({
    required AuthenticatedUser actor,
    required int distributorId,
    required bool approve,
    String? note,
  }) async {
    _requireManager(actor, 'distributors.review');
    final db = await _database.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      final rows = await txn.query('distributors',
        where: 'id = ?', whereArgs: [distributorId], limit: 1);
      if (rows.isEmpty) throw StateError('الموزع غير موجود.');
      final current = rows.first;
      if (current['status'] != 'pending') {
        throw StateError('لا يمكن مراجعة هذا الطلب لأنه ليس قيد الانتظار.');
      }
      final status = approve ? 'approved' : 'rejected';
      await txn.update('distributors', {
        'status': status, 'reviewed_at': now, 'reviewed_by': actor.id,
        'review_note': note?.trim(), 'updated_at': now,
      }, where: 'id = ?', whereArgs: [distributorId]);
      await txn.update('users', {
        'is_active': approve ? 1 : 0, 'updated_at': now,
      }, where: 'id = ?', whereArgs: [current['user_id']]);
      await txn.insert('audit_log', {
        'actor_user_id': actor.id,
        'action_key': approve ? 'distributors.approved' : 'distributors.rejected',
        'target_type': 'distributor',
        'target_id': distributorId.toString(),
        'details_json': jsonEncode({'note': note}),
        'occurred_at': now,
      });
    });
  }

  Future<void> setDistributorSuspended({
    required AuthenticatedUser actor,
    required int distributorId,
    required bool suspended,
    String? note,
  }) async {
    _requireManager(actor, 'distributors.review');
    final db = await _database.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      final rows = await txn.query('distributors',
        where: 'id = ?', whereArgs: [distributorId], limit: 1);
      if (rows.isEmpty || rows.first['status'] == 'pending' ||
          rows.first['status'] == 'rejected') {
        throw StateError('لا يمكن تغيير حالة هذا الموزع.');
      }
      await txn.update('distributors', {
        'status': suspended ? 'suspended' : 'approved',
        'review_note': note?.trim(), 'updated_at': now,
      }, where: 'id = ?', whereArgs: [distributorId]);
      await txn.update('users', {
        'is_active': suspended ? 0 : 1, 'updated_at': now,
      }, where: 'id = ?', whereArgs: [rows.first['user_id']]);
      await txn.insert('audit_log', {
        'actor_user_id': actor.id,
        'action_key': suspended ? 'distributors.suspended' : 'distributors.reactivated',
        'target_type': 'distributor', 'target_id': distributorId.toString(),
        'details_json': jsonEncode({'note': note}), 'occurred_at': now,
      });
    });
  }

  Future<int> createPackage({
    required AuthenticatedUser actor,
    required String name,
    required int dataMb,
    required int durationMinutes,
    required int validityDays,
    required int priceMinor,
    required String currencyCode,
  }) async {
    _requireManager(actor, 'vouchers.packages.manage');
    if (name.trim().isEmpty || dataMb <= 0 || durationMinutes <= 0 ||
        validityDays <= 0 || priceMinor < 0 || currencyCode.trim().isEmpty) {
      throw ArgumentError('بيانات الباقة غير صحيحة.');
    }
    final db = await _database.database;
    final now = DateTime.now().toUtc().toIso8601String();
    return db.insert('voucher_packages', {
      'package_name': name.trim(), 'data_mb': dataMb,
      'duration_minutes': durationMinutes, 'validity_days': validityDays,
      'price_minor': priceMinor, 'currency_code': currencyCode.trim().toUpperCase(),
      'is_active': 1, 'created_at': now, 'updated_at': now,
    });
  }

  Future<List<VoucherPackageRecord>> listPackages(AuthenticatedUser actor) async {
    if (actor.roleKey == 'system_manager') {
      _requireManager(actor, 'vouchers.packages.manage');
    } else {
      _requireDistributor(actor);
    }
    final db = await _database.database;
    final rows = actor.roleKey == 'system_manager'
        ? await db.query('voucher_packages', orderBy: 'package_name COLLATE NOCASE')
        : await db.rawQuery('''
            SELECT p.* FROM voucher_packages p
            JOIN distributor_package_limits l ON l.package_id = p.id
            JOIN distributors d ON d.id = l.distributor_id
            WHERE d.user_id = ? AND d.status = 'approved'
              AND p.is_active = 1 AND l.is_active = 1
            ORDER BY p.package_name COLLATE NOCASE
          ''', [actor.id]);
    return rows.map((r) => VoucherPackageRecord(
      id: r['id'] as int, name: r['package_name'] as String,
      dataMb: r['data_mb'] as int,
      durationMinutes: r['duration_minutes'] as int,
      validityDays: r['validity_days'] as int,
      priceMinor: r['price_minor'] as int,
      currencyCode: r['currency_code'] as String,
    )).toList();
  }

  Future<void> assignPackageLimit({
    required AuthenticatedUser actor,
    required int distributorId,
    required int packageId,
    required int maxCardsPerRequest,
    int? dailyCardLimit,
    int? monthlyCardLimit,
  }) async {
    _requireManager(actor, 'distributors.packages.assign');
    if (maxCardsPerRequest <= 0 ||
        (dailyCardLimit != null && dailyCardLimit <= 0) ||
        (monthlyCardLimit != null && monthlyCardLimit <= 0)) {
      throw ArgumentError('حدود الكروت يجب أن تكون أرقاماً موجبة.');
    }
    final db = await _database.database;
    final distributor = await db.query('distributors',
      columns: ['status'], where: 'id = ?', whereArgs: [distributorId], limit: 1);
    if (distributor.isEmpty || distributor.first['status'] != 'approved') {
      throw StateError('يجب اعتماد الموزع قبل تخصيص الباقات.');
    }
    final package = await db.query('voucher_packages',
      columns: ['id'], where: 'id = ? AND is_active = 1',
      whereArgs: [packageId], limit: 1);
    if (package.isEmpty) throw StateError('الباقة غير موجودة أو غير مفعلة.');
    await db.insert('distributor_package_limits', {
      'distributor_id': distributorId, 'package_id': packageId,
      'max_cards_per_request': maxCardsPerRequest,
      'daily_card_limit': dailyCardLimit,
      'monthly_card_limit': monthlyCardLimit, 'is_active': 1,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await db.insert('audit_log', {
      'actor_user_id': actor.id, 'action_key': 'distributors.package_limit_assigned',
      'target_type': 'distributor', 'target_id': distributorId.toString(),
      'details_json': jsonEncode({
        'package_id': packageId, 'max_per_request': maxCardsPerRequest,
        'daily_limit': dailyCardLimit, 'monthly_limit': monthlyCardLimit,
      }),
      'occurred_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<int> submitVoucherRequest({
    required AuthenticatedUser actor,
    required Map<int, int> quantitiesByPackage,
    String? note,
  }) async {
    _requireDistributor(actor);
    if (quantitiesByPackage.isEmpty ||
        quantitiesByPackage.values.any((quantity) => quantity <= 0)) {
      throw ArgumentError('أدخل كمية صحيحة لباقة واحدة على الأقل.');
    }
    final db = await _database.database;
    final now = DateTime.now().toUtc();
    final stamp = now.toIso8601String();
    return db.transaction((txn) async {
      final profiles = await txn.query('distributors',
        where: 'user_id = ? AND status = ?', whereArgs: [actor.id, 'approved'], limit: 1);
      if (profiles.isEmpty) throw StateError('حساب الموزع غير معتمد أو موقوف.');
      final distributorId = profiles.first['id'] as int;
      for (final entry in quantitiesByPackage.entries) {
        final limits = await txn.query('distributor_package_limits',
          where: 'distributor_id = ? AND package_id = ? AND is_active = 1',
          whereArgs: [distributorId, entry.key], limit: 1);
        if (limits.isEmpty) throw StateError('إحدى الباقات غير مخصصة لهذا الموزع.');
        final limit = limits.first;
        if (entry.value > (limit['max_cards_per_request'] as int)) {
          throw StateError('الكمية المطلوبة تتجاوز حد الطلب لإحدى الباقات.');
        }
        final daily = limit['daily_card_limit'] as int?;
        final monthly = limit['monthly_card_limit'] as int?;
        final dayStart = DateTime.utc(now.year, now.month, now.day).toIso8601String();
        final monthStart = DateTime.utc(now.year, now.month, 1).toIso8601String();
        final used = await txn.rawQuery('''
          SELECT COALESCE(SUM(i.requested_quantity), 0) AS total
          FROM voucher_request_items i JOIN voucher_requests r ON r.id = i.request_id
          WHERE r.distributor_id = ? AND i.package_id = ?
            AND r.status IN ('pending','approved','fulfilled') AND r.requested_at >= ?
        ''', [distributorId, entry.key, dayStart]);
        final dailyUsed = (used.first['total'] as int?) ?? 0;
        if (daily != null && dailyUsed + entry.value > daily) {
          throw StateError('الطلب يتجاوز الحد اليومي لهذه الباقة.');
        }
        final monthlyUsed = await txn.rawQuery('''
          SELECT COALESCE(SUM(i.requested_quantity), 0) AS total
          FROM voucher_request_items i JOIN voucher_requests r ON r.id = i.request_id
          WHERE r.distributor_id = ? AND i.package_id = ?
            AND r.status IN ('pending','approved','fulfilled') AND r.requested_at >= ?
        ''', [distributorId, entry.key, monthStart]);
        final monthCount = (monthlyUsed.first['total'] as int?) ?? 0;
        if (monthly != null && monthCount + entry.value > monthly) {
          throw StateError('الطلب يتجاوز الحد الشهري لهذه الباقة.');
        }
      }
      final requestNumber = 'VR-' + now.microsecondsSinceEpoch.toString();
      final requestId = await txn.insert('voucher_requests', {
        'request_number': requestNumber, 'distributor_id': distributorId,
        'status': 'pending', 'request_note': note?.trim(),
        'requested_at': stamp,
      });
      final batch = txn.batch();
      for (final entry in quantitiesByPackage.entries) {
        batch.insert('voucher_request_items', {
          'request_id': requestId, 'package_id': entry.key,
          'requested_quantity': entry.value,
        });
      }
      await batch.commit(noResult: true);
      await txn.insert('audit_log', {
        'actor_user_id': actor.id, 'action_key': 'vouchers.request_submitted',
        'target_type': 'voucher_request', 'target_id': requestId.toString(),
        'details_json': jsonEncode({'request_number': requestNumber,
          'items': quantitiesByPackage.map((k, v) => MapEntry(k.toString(), v))}),
        'occurred_at': stamp,
      });
      return requestId;
    });
  }

  Future<void> reviewVoucherRequest({
    required AuthenticatedUser actor,
    required int requestId,
    required bool approve,
    Map<int, int>? approvedQuantities,
    String? note,
  }) async {
    _requireManager(actor, 'distributors.requests.review');
    final db = await _database.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      final requests = await txn.query('voucher_requests',
        where: 'id = ?', whereArgs: [requestId], limit: 1);
      if (requests.isEmpty || requests.first['status'] != 'pending') {
        throw StateError('الطلب غير موجود أو تمت مراجعته سابقاً.');
      }
      final distributorRows = await txn.query('distributors',
        columns: ['status'], where: 'id = ?',
        whereArgs: [requests.first['distributor_id']], limit: 1);
      if (approve && (distributorRows.isEmpty || distributorRows.first['status'] != 'approved')) {
        throw StateError('لا يمكن اعتماد طلب موزع غير معتمد أو موقوف.');
      }
      final items = await txn.query('voucher_request_items',
        where: 'request_id = ?', whereArgs: [requestId]);
      if (approve) {
        for (final item in items) {
          final packageId = item['package_id'] as int;
          final requested = item['requested_quantity'] as int;
          final approved = approvedQuantities?[packageId] ?? requested;
          if (approved <= 0 || approved > requested) {
            throw ArgumentError('الكمية المعتمدة يجب أن تكون بين 1 والكمية المطلوبة.');
          }
          final limits = await txn.query('distributor_package_limits',
            where: 'distributor_id = ? AND package_id = ? AND is_active = 1',
            whereArgs: [requests.first['distributor_id'], packageId], limit: 1);
          if (limits.isEmpty || approved > (limits.first['max_cards_per_request'] as int)) {
            throw StateError('الكمية المعتمدة تتجاوز صلاحية الموزع.');
          }
          await txn.update('voucher_request_items', {'approved_quantity': approved},
            where: 'id = ?', whereArgs: [item['id']]);
        }
      }
      await txn.update('voucher_requests', {
        'status': approve ? 'approved' : 'rejected',
        'review_note': note?.trim(), 'reviewed_at': now, 'reviewed_by': actor.id,
      }, where: 'id = ?', whereArgs: [requestId]);
      await txn.insert('audit_log', {
        'actor_user_id': actor.id,
        'action_key': approve ? 'vouchers.request_approved' : 'vouchers.request_rejected',
        'target_type': 'voucher_request', 'target_id': requestId.toString(),
        'details_json': jsonEncode({'note': note, 'approved_quantities': approvedQuantities?.map((k, v) => MapEntry(k.toString(), v))}),
        'occurred_at': now,
      });
    });
  }

  Future<List<Map<String, Object?>>> listVoucherRequests(AuthenticatedUser actor) async {
    final db = await _database.database;
    if (actor.roleKey == 'system_manager') {
      _requireManager(actor, 'distributors.requests.review');
      return db.rawQuery('''
        SELECT r.*, d.business_name, u.username,
          (SELECT COALESCE(SUM(requested_quantity),0) FROM voucher_request_items WHERE request_id=r.id) AS requested_total
        FROM voucher_requests r JOIN distributors d ON d.id=r.distributor_id
        JOIN users u ON u.id=d.user_id ORDER BY r.requested_at DESC
      ''');
    }
    _requireDistributor(actor);
    return db.rawQuery('''
      SELECT r.*, d.business_name,
        (SELECT COALESCE(SUM(requested_quantity),0) FROM voucher_request_items WHERE request_id=r.id) AS requested_total
      FROM voucher_requests r JOIN distributors d ON d.id=r.distributor_id
      WHERE d.user_id = ? ORDER BY r.requested_at DESC
    ''', [actor.id]);
  }

  /// Delivers approved quantities into the distributor's stock ledger.
  /// Approval alone never changes stock; this action is explicit and idempotent.
  Future<void> deliverApprovedVoucherRequest({
    required AuthenticatedUser actor,
    required int requestId,
    String? note,
  }) async {
    _requireManager(actor, 'distributors.requests.review');
    final db = await _database.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      final requests = await txn.query('voucher_requests',
        where: 'id = ?', whereArgs: [requestId], limit: 1);
      if (requests.isEmpty || requests.first['status'] != 'approved') {
        throw StateError('يجب أن يكون الطلب معتمداً ولم يسبق تسليمه.');
      }
      final distributorId = requests.first['distributor_id'] as int;
      final items = await txn.query('voucher_request_items',
        where: 'request_id = ?', whereArgs: [requestId]);
      if (items.isEmpty) throw StateError('الطلب لا يحتوي على أصناف.');
      for (final item in items) {
        final quantity = item['approved_quantity'] as int? ??
            item['requested_quantity'] as int;
        if (quantity <= 0) throw StateError('كمية التسليم غير صحيحة.');
        final packageRows = await txn.query('voucher_packages',
          where: 'id = ?', whereArgs: [item['package_id']], limit: 1);
        if (packageRows.isEmpty) throw StateError('تعريف الباقة غير موجود.');
        final package = packageRows.first;
        final snapshot = <String, Object?>{
          'package_id': package['id'], 'package_name': package['package_name'],
          'data_mb': package['data_mb'], 'duration_minutes': package['duration_minutes'],
          'validity_days': package['validity_days'], 'price_minor': package['price_minor'],
          'currency_code': package['currency_code'],
        };
        for (var index = 0; index < quantity; index++) {
          final credential = await _credentialStore.createCredential();
          await txn.insert('vouchers', {
            'username': credential.username,
            'encrypted_password': credential.encryptedPassword,
            'encryption_nonce': credential.nonce,
            'encryption_mac': credential.mac,
            'package_id': item['package_id'],
            'distributor_id': distributorId,
            'request_id': requestId,
            'package_snapshot_json': jsonEncode(snapshot),
            'status': 'assigned', 'created_at': now, 'delivered_at': now,
          });
        }
        await txn.insert('distributor_stock_movements', {
          'distributor_id': distributorId,
          'package_id': item['package_id'],
          'movement_type': 'delivery',
          'quantity': quantity,
          'reference_type': 'voucher_request',
          'reference_id': requestId,
          'note': note?.trim(),
          'actor_user_id': actor.id,
          'occurred_at': now,
        });
      }
      await txn.update('voucher_requests', {'status': 'fulfilled'},
        where: 'id = ? AND status = ?', whereArgs: [requestId, 'approved']);
      await txn.insert('audit_log', {
        'actor_user_id': actor.id,
        'action_key': 'vouchers.request_delivered',
        'target_type': 'voucher_request',
        'target_id': requestId.toString(),
        'details_json': jsonEncode({'note': note}),
        'occurred_at': now,
      });
    });
  }

  /// Records retail sales reported by the distributor and consumes their stock.
  /// A sale is operational reporting; it does not automatically settle the network account.
  Future<int> recordDistributorSale({
    required AuthenticatedUser actor,
    required int packageId,
    required int quantity,
    required int unitPriceMinor,
    required String currencyCode,
    String? note,
  }) async {
    _requireDistributor(actor);
    if (quantity <= 0 || unitPriceMinor < 0 || currencyCode.trim().isEmpty) {
      throw ArgumentError('بيانات البيع غير صحيحة.');
    }
    final db = await _database.database;
    final now = DateTime.now().toUtc().toIso8601String();
    return db.transaction((txn) async {
      final profiles = await txn.query('distributors',
        columns: ['id'], where: "user_id = ? AND status = 'approved'",
        whereArgs: [actor.id], limit: 1);
      if (profiles.isEmpty) throw StateError('حساب الموزع غير معتمد أو موقوف.');
      final distributorId = profiles.first['id'] as int;
      final stockRows = await txn.rawQuery('''
        SELECT COALESCE(SUM(CASE
          WHEN movement_type IN ('delivery','return_in','adjustment_in') THEN quantity
          WHEN movement_type IN ('sale','return_out','adjustment_out') THEN -quantity
          ELSE 0 END),0) AS balance
        FROM distributor_stock_movements
        WHERE distributor_id = ? AND package_id = ?
      ''', [distributorId, packageId]);
      final available = (stockRows.first['balance'] as int?) ?? 0;
      if (quantity > available) {
        throw StateError('المخزون غير كافٍ. المتاح: $available كرت.');
      }
      final packageRows = await txn.query('voucher_packages',
        columns: ['currency_code'], where: 'id = ? AND is_active = 1',
        whereArgs: [packageId], limit: 1);
      if (packageRows.isEmpty) throw StateError('الباقة غير موجودة أو غير مفعلة.');
      final normalizedCurrency = currencyCode.trim().toUpperCase();
      final saleId = await txn.insert('distributor_sales', {
        'distributor_id': distributorId, 'package_id': packageId,
        'quantity': quantity, 'unit_price_minor': unitPriceMinor,
        'currency_code': normalizedCurrency, 'note': note?.trim(),
        'sold_at': now,
      });
      final voucherRows = await txn.query('vouchers',
        columns: ['id'],
        where: "distributor_id = ? AND package_id = ? AND status = 'assigned'",
        whereArgs: [distributorId, packageId], orderBy: 'id ASC', limit: quantity);
      if (voucherRows.length != quantity) {
        throw StateError('عدد هويات الكروت لا يطابق رصيد المخزون؛ أوقف البيع وراجع السجلات.');
      }
      final soldIds = voucherRows.map((row) => row['id'] as int).toList();
      final placeholders = List.filled(soldIds.length, '?').join(',');
      await txn.rawUpdate(
        "UPDATE vouchers SET status = 'sold', sold_at = ? WHERE id IN ($placeholders)",
        [now, ...soldIds],
      );
      await txn.insert('distributor_stock_movements', {
        'distributor_id': distributorId, 'package_id': packageId,
        'movement_type': 'sale', 'quantity': quantity,
        'reference_type': 'distributor_sale', 'reference_id': saleId,
        'note': note?.trim(), 'actor_user_id': actor.id, 'occurred_at': now,
      });
      await txn.insert('audit_log', {
        'actor_user_id': actor.id, 'action_key': 'distributors.sale_recorded',
        'target_type': 'distributor_sale', 'target_id': saleId.toString(),
        'details_json': jsonEncode({'package_id': packageId, 'quantity': quantity,
          'unit_price_minor': unitPriceMinor, 'currency_code': normalizedCurrency}),
        'occurred_at': now,
      });
      return saleId;
    });
  }

  /// Adds a manager-entered charge, payment, or adjustment to the distributor account.
  /// Debit increases the amount due to the network; credit reduces it.
  Future<int> recordDistributorAccountEntry({
    required AuthenticatedUser actor,
    required int distributorId,
    required String entryType,
    required String direction,
    required int amountMinor,
    required String currencyCode,
    String? referenceType,
    int? referenceId,
    String? note,
  }) async {
    _requireManager(actor, 'distributors.manage');
    const allowedTypes = {'charge', 'payment', 'adjustment'};
    if (!allowedTypes.contains(entryType) ||
        (direction != 'debit' && direction != 'credit') ||
        (entryType == 'charge' && direction != 'debit') ||
        (entryType == 'payment' && direction != 'credit') ||
        amountMinor <= 0 || currencyCode.trim().isEmpty) {
      throw ArgumentError('بيانات القيد المالي غير صحيحة.');
    }
    final db = await _database.database;
    final distributor = await db.query('distributors',
      columns: ['id'], where: 'id = ?', whereArgs: [distributorId], limit: 1);
    if (distributor.isEmpty) throw StateError('الموزع غير موجود.');
    final now = DateTime.now().toUtc().toIso8601String();
    return db.transaction((txn) async {
      final id = await txn.insert('distributor_account_entries', {
        'distributor_id': distributorId, 'entry_type': entryType,
        'direction': direction, 'amount_minor': amountMinor,
        'currency_code': currencyCode.trim().toUpperCase(),
        'reference_type': referenceType, 'reference_id': referenceId,
        'note': note?.trim(), 'actor_user_id': actor.id, 'occurred_at': now,
      });
      await txn.insert('audit_log', {
        'actor_user_id': actor.id, 'action_key': 'distributors.account_entry_recorded',
        'target_type': 'distributor_account_entry', 'target_id': id.toString(),
        'details_json': jsonEncode({'entry_type': entryType, 'direction': direction,
          'amount_minor': amountMinor, 'currency_code': currencyCode.trim().toUpperCase(),
          'reference_type': referenceType, 'reference_id': referenceId}),
        'occurred_at': now,
      });
      return id;
    });
  }

  Future<List<Map<String, Object?>>> listDistributorStock(
    AuthenticatedUser actor, {int? distributorId}) async {
    final db = await _database.database;
    int targetId;
    if (actor.roleKey == 'system_manager') {
      _requireManager(actor, 'distributors.manage');
      if (distributorId == null) {
        return db.rawQuery('''
          SELECT d.id AS distributor_id, d.business_name, p.id AS package_id,
            p.package_name, p.currency_code, p.price_minor,
            COALESCE(SUM(CASE WHEN m.movement_type='delivery' THEN m.quantity ELSE 0 END),0) AS received_quantity,
            COALESCE(SUM(CASE WHEN m.movement_type='sale' THEN m.quantity ELSE 0 END),0) AS sold_quantity,
            COALESCE(SUM(CASE
              WHEN m.movement_type IN ('delivery','return_in','adjustment_in') THEN m.quantity
              WHEN m.movement_type IN ('sale','return_out','adjustment_out') THEN -m.quantity
              ELSE 0 END),0) AS stock_balance
          FROM distributors d CROSS JOIN voucher_packages p
          LEFT JOIN distributor_stock_movements m
            ON m.distributor_id=d.id AND m.package_id=p.id
          GROUP BY d.id,p.id ORDER BY d.business_name,p.package_name
        ''');
      }
      targetId = distributorId;
    } else {
      _requireDistributor(actor);
      final rows = await db.query('distributors', columns: ['id'],
        where: "user_id = ? AND status = 'approved'", whereArgs: [actor.id], limit: 1);
      if (rows.isEmpty) throw StateError('حساب الموزع غير معتمد أو موقوف.');
      targetId = rows.first['id'] as int;
      if (distributorId != null && distributorId != targetId) {
        throw StateError('لا يمكنك الاطلاع على مخزون موزع آخر.');
      }
    }
    return db.rawQuery('''
      SELECT d.id AS distributor_id, d.business_name, p.id AS package_id,
        p.package_name, p.currency_code, p.price_minor,
        COALESCE(SUM(CASE WHEN m.movement_type='delivery' THEN m.quantity ELSE 0 END),0) AS received_quantity,
        COALESCE(SUM(CASE WHEN m.movement_type='sale' THEN m.quantity ELSE 0 END),0) AS sold_quantity,
        COALESCE(SUM(CASE
          WHEN m.movement_type IN ('delivery','return_in','adjustment_in') THEN m.quantity
          WHEN m.movement_type IN ('sale','return_out','adjustment_out') THEN -m.quantity
          ELSE 0 END),0) AS stock_balance
      FROM distributors d CROSS JOIN voucher_packages p
      LEFT JOIN distributor_stock_movements m
        ON m.distributor_id=d.id AND m.package_id=p.id
      WHERE d.id = ? GROUP BY d.id,p.id ORDER BY p.package_name
    ''', [targetId]);
  }

  Future<List<Map<String, Object?>>> listDistributorAccount(
    AuthenticatedUser actor, {int? distributorId}) async {
    final db = await _database.database;
    int targetId;
    if (actor.roleKey == 'system_manager') {
      _requireManager(actor, 'distributors.manage');
      if (distributorId == null) {
        return db.rawQuery('''
          SELECT d.id AS distributor_id, d.business_name, e.currency_code,
            COALESCE(SUM(CASE WHEN e.entry_type='charge' THEN e.amount_minor ELSE 0 END),0) AS charges_minor,
            COALESCE(SUM(CASE WHEN e.entry_type='payment' THEN e.amount_minor ELSE 0 END),0) AS payments_minor,
            COALESCE(SUM(CASE WHEN e.direction='debit' THEN e.amount_minor
              WHEN e.direction='credit' THEN -e.amount_minor ELSE 0 END),0) AS balance_minor
          FROM distributors d LEFT JOIN distributor_account_entries e ON e.distributor_id=d.id
          GROUP BY d.id,e.currency_code ORDER BY d.business_name,e.currency_code
        ''');
      }
      targetId = distributorId;
    } else {
      _requireDistributor(actor);
      final rows = await db.query('distributors', columns: ['id'],
        where: "user_id = ? AND status = 'approved'", whereArgs: [actor.id], limit: 1);
      if (rows.isEmpty) throw StateError('حساب الموزع غير معتمد أو موقوف.');
      targetId = rows.first['id'] as int;
      if (distributorId != null && distributorId != targetId) {
        throw StateError('لا يمكنك الاطلاع على حساب موزع آخر.');
      }
    }
    return db.rawQuery('''
      SELECT d.id AS distributor_id, d.business_name, e.currency_code,
        COALESCE(SUM(CASE WHEN e.entry_type='charge' THEN e.amount_minor ELSE 0 END),0) AS charges_minor,
        COALESCE(SUM(CASE WHEN e.entry_type='payment' THEN e.amount_minor ELSE 0 END),0) AS payments_minor,
        COALESCE(SUM(CASE WHEN e.direction='debit' THEN e.amount_minor
          WHEN e.direction='credit' THEN -e.amount_minor ELSE 0 END),0) AS balance_minor
      FROM distributors d LEFT JOIN distributor_account_entries e ON e.distributor_id=d.id
      WHERE d.id = ? GROUP BY d.id,e.currency_code ORDER BY e.currency_code
    ''', [targetId]);
  }

  /// Lists actual voucher identities. Distributors can only see their own cards.
  Future<List<Map<String, Object?>>> listVoucherCredentials(
    AuthenticatedUser actor, {String? status}) async {
    final db = await _database.database;
    if (actor.roleKey == 'system_manager') {
      _requireManager(actor, 'distributors.manage');
      final where = status == null ? '' : 'WHERE v.status = ?';
      return db.rawQuery('''
        SELECT v.id, v.username, v.package_snapshot_json, v.status,
          v.created_at, v.delivered_at, v.sold_at, v.activated_at, v.expires_at,
          d.business_name, p.package_name
        FROM vouchers v
        JOIN distributors d ON d.id = v.distributor_id
        JOIN voucher_packages p ON p.id = v.package_id
        $where ORDER BY v.id DESC
      ''', status == null ? [] : [status]);
    }
    _requireDistributor(actor);
    final profiles = await db.query('distributors', columns: ['id'],
      where: "user_id = ? AND status = 'approved'", whereArgs: [actor.id], limit: 1);
    if (profiles.isEmpty) throw StateError('حساب الموزع غير معتمد أو موقوف.');
    final distributorId = profiles.first['id'] as int;
    final where = status == null
      ? 'WHERE v.distributor_id = ?'
      : 'WHERE v.distributor_id = ? AND v.status = ?';
    return db.rawQuery('''
      SELECT v.id, v.username, v.package_snapshot_json, v.status,
        v.created_at, v.delivered_at, v.sold_at, v.activated_at, v.expires_at,
        d.business_name, p.package_name
      FROM vouchers v
      JOIN distributors d ON d.id = v.distributor_id
      JOIN voucher_packages p ON p.id = v.package_id
      $where ORDER BY v.id DESC
    ''', status == null ? [distributorId] : [distributorId, status]);
  }

  Future<String> getNetworkDisplayName() async {
    final db = await _database.database;
    final rows = await db.query('network_settings',
      columns: ['setting_value'], where: "setting_key = 'network_name'", limit: 1);
    if (rows.isEmpty) return 'Internet Service';
    return rows.first['setting_value'] as String;
  }

  /// Decrypts a card password only for its owning distributor or an authorized manager.
  Future<String> revealVoucherPassword(
    AuthenticatedUser actor, int voucherId) async {
    final db = await _database.database;
    final rows = await db.query('vouchers',
      where: 'id = ?', whereArgs: [voucherId], limit: 1);
    if (rows.isEmpty) throw StateError('الكرت غير موجود.');
    final voucher = rows.first;
    if (actor.roleKey == 'system_manager') {
      _requireManager(actor, 'distributors.manage');
    } else {
      _requireDistributor(actor);
      final owners = await db.query('distributors', columns: ['id'],
        where: "user_id = ? AND status = 'approved'", whereArgs: [actor.id], limit: 1);
      if (owners.isEmpty || owners.first['id'] != voucher['distributor_id']) {
        throw StateError('لا يمكنك عرض بيانات كرت لا يخص حسابك.');
      }
    }
    return _credentialStore.revealPassword(
      username: voucher['username'] as String,
      encryptedPassword: voucher['encrypted_password'] as String,
      nonce: voucher['encryption_nonce'] as String,
      mac: voucher['encryption_mac'] as String,
    );
  }

  Future<List<Map<String, Object?>>> listDistributorSales(
    AuthenticatedUser actor, {int? distributorId}) async {
    final db = await _database.database;
    if (actor.roleKey == 'system_manager') {
      _requireManager(actor, 'distributors.manage');
    } else {
      _requireDistributor(actor);
      final rows = await db.query('distributors', columns: ['id'],
        where: "user_id = ? AND status = 'approved'", whereArgs: [actor.id], limit: 1);
      if (rows.isEmpty) throw StateError('حساب الموزع غير معتمد أو موقوف.');
      final ownId = rows.first['id'] as int;
      if (distributorId != null && distributorId != ownId) {
        throw StateError('لا يمكنك الاطلاع على مبيعات موزع آخر.');
      }
      distributorId = ownId;
    }
    final where = distributorId == null ? '' : 'WHERE s.distributor_id = ?';
    return db.rawQuery('''
      SELECT s.*, d.business_name, p.package_name,
        (s.quantity * s.unit_price_minor) AS total_minor
      FROM distributor_sales s JOIN distributors d ON d.id=s.distributor_id
      JOIN voucher_packages p ON p.id=s.package_id
      $where ORDER BY s.sold_at DESC
    ''', distributorId == null ? [] : [distributorId]);
  }

}
