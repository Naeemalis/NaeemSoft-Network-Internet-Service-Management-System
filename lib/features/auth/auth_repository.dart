import 'package:sqflite/sqflite.dart';
import '../../data/local/app_database.dart';
import 'password_hasher.dart';

class AuthenticatedUser {
  const AuthenticatedUser({
    required this.id, required this.username, required this.displayName,
    required this.roleKey, required this.mustChangePassword, required this.permissions,
  });
  final int id;
  final String username;
  final String displayName;
  final String roleKey;
  final bool mustChangePassword;
  final Set<String> permissions;
  bool can(String permission) => permissions.contains(permission);
}

class AuthRepository {
  AuthRepository({AppDatabase? appDatabase, PasswordHasher? passwordHasher})
      : _appDatabase = appDatabase ?? AppDatabase.instance,
        _passwordHasher = passwordHasher ?? PasswordHasher();
  final AppDatabase _appDatabase;
  final PasswordHasher _passwordHasher;

  Future<bool> hasAnyUser() async {
    final db = await _appDatabase.database;
    final rows = await db.rawQuery('SELECT COUNT(*) AS total FROM users');
    return (rows.first['total'] as int) > 0;
  }

  /// Called only by the first-run setup flow on the local device.
  Future<void> createInitialManager({
    required String username, required String displayName, required String password,
  }) async {
    final normalized = username.trim();
    if (normalized.length < 3) throw ArgumentError('اسم المستخدم يجب ألا يقل عن 3 أحرف.');
    if (password.length < 12) throw ArgumentError('كلمة المرور يجب ألا تقل عن 12 حرفاً.');
    final db = await _appDatabase.database;
    if (await hasAnyUser()) throw StateError('تم إنشاء حساب مدير النظام مسبقاً.');
    final secret = await _passwordHasher.hash(password);
    final now = DateTime.now().toUtc().toIso8601String();
    await db.insert('users', {
      'username':normalized, 'display_name':displayName.trim(),
      'password_hash':secret.hash, 'password_salt':secret.salt,
      'role_key':'system_manager', 'is_active':1, 'must_change_password':0,
      'created_at':now, 'updated_at':now,
    });
  }


  /// Atomically creates the first manager and stores the network identity.
  /// Either all setup records are committed, or none of them are.
  Future<void> initializeInstallation({
    required String username,
    required String displayName,
    required String password,
    required Map<String, String> networkSettings,
  }) async {
    final normalized = username.trim();
    if (normalized.length < 3) {
      throw ArgumentError('اسم المستخدم يجب ألا يقل عن 3 أحرف.');
    }
    if (displayName.trim().isEmpty) {
      throw ArgumentError('اسم المدير مطلوب.');
    }
    if (password.length < 12) {
      throw ArgumentError('كلمة المرور يجب ألا تقل عن 12 أحرف.');
    }
    final db = await _appDatabase.database;
    final secret = await _passwordHasher.hash(password);
    final now = DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      final count = Sqflite.firstIntValue(
        await txn.rawQuery('SELECT COUNT(*) FROM users'),
      ) ?? 0;
      if (count > 0) {
        throw StateError('تم إنشاء حساب مدير النظام مسبقاً.');
      }
      await txn.insert('users', {
        'username': normalized,
        'display_name': displayName.trim(),
        'password_hash': secret.hash,
        'password_salt': secret.salt,
        'role_key': 'system_manager',
        'is_active': 1,
        'must_change_password': 0,
        'created_at': now,
        'updated_at': now,
      });
      final batch = txn.batch();
      for (final entry in networkSettings.entries) {
        batch.insert('network_settings', {
          'setting_key': entry.key,
          'setting_value': entry.value,
          'updated_at': now,
        });
      }
      await batch.commit(noResult: true);
      await txn.insert('audit_log', {
        'action_key': 'installation.initialized',
        'target_type': 'installation',
        'target_id': 'local',
        'details_json': '{"source":"first_run_setup"}',
        'occurred_at': now,
      });
    });
  }

  Future<AuthenticatedUser?> signIn({required String username, required String password}) async {
    final db = await _appDatabase.database;
    final rows = await db.query('users',
      where:'username = ? AND is_active = 1', whereArgs:[username.trim()], limit:1);
    if (rows.isEmpty) return null;
    final row = rows.first;
    final valid = await _passwordHasher.verify(
      password:password, encodedHash:row['password_hash'] as String,
      encodedSalt:row['password_salt'] as String);
    if (!valid) return null;
    final permissionRows = await db.rawQuery(
      '''SELECT permission_key FROM role_permissions WHERE role_key = ?
         UNION
         SELECT permission_key FROM user_permissions
         WHERE user_id = ? AND is_allowed = 1''',
      [row['role_key'], row['id']]);
    final id = row['id'] as int;
    await db.insert('audit_log', {
      'actor_user_id':id, 'action_key':'auth.login', 'target_type':'user',
      'target_id':id.toString(), 'occurred_at':DateTime.now().toUtc().toIso8601String(),
    });
    return AuthenticatedUser(
      id:id, username:row['username'] as String, displayName:row['display_name'] as String,
      roleKey:row['role_key'] as String,
      mustChangePassword:(row['must_change_password'] as int) == 1,
      permissions:permissionRows.map((r) => r['permission_key'] as String).toSet(),
    );
  }

  Future<void> recordLogout(AuthenticatedUser user) async {
    final db = await _appDatabase.database;
    await db.insert('audit_log', {
      'actor_user_id':user.id, 'action_key':'auth.logout', 'target_type':'user',
      'target_id':user.id.toString(), 'occurred_at':DateTime.now().toUtc().toIso8601String(),
    });
  }
}
