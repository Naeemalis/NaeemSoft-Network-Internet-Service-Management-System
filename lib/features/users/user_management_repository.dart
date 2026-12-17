import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../data/local/app_database.dart';
import '../auth/auth_repository.dart';
import '../auth/password_hasher.dart';

class ManagedAccount {
  const ManagedAccount({
    required this.id,
    required this.username,
    required this.displayName,
    required this.roleKey,
    required this.isActive,
    required this.permissions,
  });

  final int id;
  final String username;
  final String displayName;
  final String roleKey;
  final bool isActive;
  final Set<String> permissions;
}

class UserManagementRepository {
  UserManagementRepository({
    AppDatabase? database,
    PasswordHasher? passwordHasher,
  })  : _database = database ?? AppDatabase.instance,
        _hasher = passwordHasher ?? PasswordHasher();

  final AppDatabase _database;
  final PasswordHasher _hasher;

  static const assignableRoles = <String, String>{
    'network_operator': 'مشغل الشبكة',
    'distributor': 'موزع الكروت',
  };

  Future<List<Map<String, String>>> getPermissionCatalog(
    AuthenticatedUser actor,
  ) async {
    _requireManager(actor);
    final db = await _database.database;
    final rows = await db.query('permissions', orderBy: 'permission_key');
    return rows
        .map((row) => {
              'key': row['permission_key'] as String,
              'description': row['description'] as String,
            })
        .toList();
  }

  Future<List<ManagedAccount>> listAccounts(AuthenticatedUser actor) async {
    _requireManager(actor);
    final db = await _database.database;
    final users = await db.query('users', orderBy: 'display_name COLLATE NOCASE');
    final result = <ManagedAccount>[];
    for (final row in users) {
      final id = row['id'] as int;
      final permissionRows = await db.query(
        'user_permissions',
        columns: ['permission_key'],
        where: 'user_id = ? AND is_allowed = 1',
        whereArgs: [id],
      );
      result.add(ManagedAccount(
        id: id,
        username: row['username'] as String,
        displayName: row['display_name'] as String,
        roleKey: row['role_key'] as String,
        isActive: (row['is_active'] as int) == 1,
        permissions: permissionRows
            .map((permission) => permission['permission_key'] as String)
            .toSet(),
      ));
    }
    return result;
  }

  Future<void> createAccount({
    required AuthenticatedUser actor,
    required String username,
    required String displayName,
    required String password,
    required String roleKey,
    required Set<String> permissions,
  }) async {
    _requireManager(actor);
    if (!assignableRoles.containsKey(roleKey)) {
      throw ArgumentError('نوع الحساب غير مسموح.');
    }
    final normalizedUsername = username.trim();
    final normalizedName = displayName.trim();
    if (normalizedUsername.length < 3) {
      throw ArgumentError('اسم المستخدم يجب ألا يقل عن 3 أحرف.');
    }
    if (normalizedName.isEmpty) throw ArgumentError('اسم المستخدم الظاهر مطلوب.');
    if (password.length < 12) {
      throw ArgumentError('كلمة المرور يجب ألا تقل عن 12 حرفاً.');
    }

    final db = await _database.database;
    final catalog = await db.query('permissions', columns: ['permission_key']);
    final knownKeys = catalog.map((r) => r['permission_key'] as String).toSet();
    if (!knownKeys.containsAll(permissions)) {
      throw ArgumentError('توجد صلاحية غير معروفة.');
    }
    final secret = await _hasher.hash(password);
    final now = DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      final id = await txn.insert('users', {
        'username': normalizedUsername,
        'display_name': normalizedName,
        'password_hash': secret.hash,
        'password_salt': secret.salt,
        'role_key': roleKey,
        'is_active': 1,
        'must_change_password': 0,
        'created_at': now,
        'updated_at': now,
      });
      final batch = txn.batch();
      for (final key in permissions) {
        batch.insert('user_permissions', {
          'user_id': id,
          'permission_key': key,
          'is_allowed': 1,
        });
      }
      await batch.commit(noResult: true);
      await txn.insert('audit_log', {
        'actor_user_id': actor.id,
        'action_key': 'users.account_created',
        'target_type': 'user',
        'target_id': id.toString(),
        'details_json': jsonEncode({
          'username': normalizedUsername,
          'role': roleKey,
          'permissions': permissions.toList()..sort(),
        }),
        'occurred_at': now,
      });
    });
  }

  Future<void> setAccountPermissions({
    required AuthenticatedUser actor,
    required int userId,
    required Set<String> permissions,
  }) async {
    _requireManager(actor);
    final db = await _database.database;
    final target = await db.query(
      'users',
      columns: ['role_key'],
      where: 'id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    if (target.isEmpty || target.first['role_key'] == 'system_manager') {
      throw StateError('لا يمكن تعديل صلاحيات حساب مدير النظام.');
    }
    final catalog = await db.query('permissions', columns: ['permission_key']);
    final knownKeys = catalog.map((r) => r['permission_key'] as String).toSet();
    if (!knownKeys.containsAll(permissions)) {
      throw ArgumentError('توجد صلاحية غير معروفة.');
    }
    final now = DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      await txn.delete('user_permissions', where: 'user_id = ?', whereArgs: [userId]);
      final batch = txn.batch();
      for (final key in permissions) {
        batch.insert('user_permissions', {
          'user_id': userId,
          'permission_key': key,
          'is_allowed': 1,
        });
      }
      await batch.commit(noResult: true);
      await txn.insert('audit_log', {
        'actor_user_id': actor.id,
        'action_key': 'users.permissions_updated',
        'target_type': 'user',
        'target_id': userId.toString(),
        'details_json': jsonEncode({'permissions': permissions.toList()..sort()}),
        'occurred_at': now,
      });
    });
  }

  Future<void> setAccountActive({
    required AuthenticatedUser actor,
    required int userId,
    required bool isActive,
  }) async {
    _requireManager(actor);
    if (actor.id == userId) {
      throw StateError('لا يمكن إيقاف حسابك الحالي.');
    }
    final db = await _database.database;
    final rows = await db.query(
      'users',
      columns: ['role_key'],
      where: 'id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    if (rows.isEmpty || rows.first['role_key'] == 'system_manager') {
      throw StateError('لا يمكن إيقاف حساب مدير النظام.');
    }
    final now = DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      await txn.update(
        'users',
        {'is_active': isActive ? 1 : 0, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [userId],
      );
      await txn.insert('audit_log', {
        'actor_user_id': actor.id,
        'action_key': isActive ? 'users.account_activated' : 'users.account_deactivated',
        'target_type': 'user',
        'target_id': userId.toString(),
        'occurred_at': now,
      });
    });
  }

  void _requireManager(AuthenticatedUser actor) {
    if (actor.roleKey != 'system_manager' || !actor.can('users.manage')) {
      throw StateError('ليست لديك صلاحية إدارة المستخدمين.');
    }
  }
}
