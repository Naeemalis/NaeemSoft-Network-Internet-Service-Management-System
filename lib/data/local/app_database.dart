import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Local operational database, isolated per network installation.
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();
  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    final root = await getDatabasesPath();
    _database = await openDatabase(
      p.join(root, 'naeemsoft_network.db'),
      version: 2,
      onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: _createSchema,
      onUpgrade: _upgradeSchema,
    );
    return _database!;
  }

  Future<void> _createSchema(Database db, int version) async {
    await db.execute('''CREATE TABLE users (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      username TEXT NOT NULL COLLATE NOCASE UNIQUE,
      display_name TEXT NOT NULL,
      password_hash TEXT NOT NULL,
      password_salt TEXT NOT NULL,
      role_key TEXT NOT NULL,
      is_active INTEGER NOT NULL DEFAULT 1,
      must_change_password INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )''');
    await db.execute('''CREATE TABLE roles (
      role_key TEXT PRIMARY KEY, display_name TEXT NOT NULL,
      is_system_role INTEGER NOT NULL DEFAULT 1
    )''');
    await db.execute('''CREATE TABLE permissions (
      permission_key TEXT PRIMARY KEY, description TEXT NOT NULL
    )''');
    await db.execute('''CREATE TABLE role_permissions (
      role_key TEXT NOT NULL, permission_key TEXT NOT NULL,
      PRIMARY KEY(role_key, permission_key),
      FOREIGN KEY(role_key) REFERENCES roles(role_key),
      FOREIGN KEY(permission_key) REFERENCES permissions(permission_key)
    )''');
    await db.execute('''CREATE TABLE network_devices (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      stable_key TEXT NOT NULL UNIQUE, display_name TEXT, vendor TEXT,
      model TEXT, device_type TEXT, management_address TEXT, mac_address TEXT,
      parent_stable_key TEXT,
      discovery_method TEXT NOT NULL DEFAULT 'automatic',
      status TEXT NOT NULL DEFAULT 'unknown', last_seen_at TEXT,
      credential_reference TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL
    )''');
    await db.execute('''CREATE TABLE user_permissions (
      user_id INTEGER NOT NULL, permission_key TEXT NOT NULL,
      is_allowed INTEGER NOT NULL DEFAULT 1,
      PRIMARY KEY(user_id, permission_key),
      FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE,
      FOREIGN KEY(permission_key) REFERENCES permissions(permission_key)
    )''');
    await db.execute('''CREATE TABLE network_settings (\n      setting_key TEXT PRIMARY KEY, setting_value TEXT NOT NULL, updated_at TEXT NOT NULL\n    )''');\n    await db.execute('''CREATE TABLE audit_log (
      id INTEGER PRIMARY KEY AUTOINCREMENT, actor_user_id INTEGER,
      action_key TEXT NOT NULL, target_type TEXT, target_id TEXT,
      details_json TEXT, occurred_at TEXT NOT NULL,
      FOREIGN KEY(actor_user_id) REFERENCES users(id)
    )''');
    await db.execute('CREATE INDEX idx_devices_parent ON network_devices(parent_stable_key)');
    await db.execute('CREATE INDEX idx_audit_occurred ON audit_log(occurred_at)');

    await db.insert('roles', {'role_key':'system_manager','display_name':'مدير النظام'});
    await db.insert('roles', {'role_key':'network_operator','display_name':'مشغل الشبكة'});
    await db.insert('roles', {'role_key':'distributor','display_name':'موزع الكروت'});

    const permissions = <String, String>{
      'network.devices.discover':'اكتشاف أجهزة الشبكة',
      'network.devices.configure':'إضافة أجهزة الشبكة وإعداد اتصالها',
      'network.devices.view':'عرض أجهزة الشبكة وحالتها',
      'network.sessions.view':'عرض العملاء المتصلين',
      'network.sessions.disconnect':'فصل جلسة عميل',
      'vouchers.generate':'طلب أو توليد كروت الإنترنت',
      'vouchers.print':'طباعة كروت الإنترنت',
      'distributors.manage':'إدارة الموزعين',
      'users.manage':'إدارة المستخدمين والصلاحيات',
      'reports.view':'عرض التقارير',
      'settings.manage':'إدارة إعدادات النظام',
    };
    final batch = db.batch();
    for (final entry in permissions.entries) {
      batch.insert('permissions', {'permission_key':entry.key,'description':entry.value});
      batch.insert('role_permissions', {'role_key':'system_manager','permission_key':entry.key});
    }
    await batch.commit(noResult: true);
  }
  Future<void> _upgradeSchema(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('''CREATE TABLE user_permissions (
        user_id INTEGER NOT NULL, permission_key TEXT NOT NULL,
        is_allowed INTEGER NOT NULL DEFAULT 1,
        PRIMARY KEY(user_id, permission_key),
        FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY(permission_key) REFERENCES permissions(permission_key)
      )''');
    }
  }
}
