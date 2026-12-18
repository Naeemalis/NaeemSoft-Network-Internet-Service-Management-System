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
      version: 9,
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

    await db.execute('''CREATE TABLE distributors (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      user_id INTEGER NOT NULL UNIQUE,
      business_name TEXT NOT NULL,
      contact_name TEXT NOT NULL,
      phone TEXT NOT NULL,
      address TEXT,
      status TEXT NOT NULL DEFAULT 'pending',
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      reviewed_at TEXT,
      reviewed_by INTEGER,
      review_note TEXT,
      FOREIGN KEY(user_id) REFERENCES users(id),
      FOREIGN KEY(reviewed_by) REFERENCES users(id)
    )''');
    await db.execute('''CREATE TABLE voucher_packages (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      package_name TEXT NOT NULL,
      data_mb INTEGER NOT NULL,
      duration_minutes INTEGER NOT NULL,
      validity_days INTEGER NOT NULL,
      price_minor INTEGER NOT NULL,
      currency_code TEXT NOT NULL,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )''');
    await db.execute('''CREATE TABLE distributor_package_limits (
      distributor_id INTEGER NOT NULL,
      package_id INTEGER NOT NULL,
      max_cards_per_request INTEGER NOT NULL,
      daily_card_limit INTEGER,
      monthly_card_limit INTEGER,
      is_active INTEGER NOT NULL DEFAULT 1,
      PRIMARY KEY(distributor_id, package_id),
      FOREIGN KEY(distributor_id) REFERENCES distributors(id) ON DELETE CASCADE,
      FOREIGN KEY(package_id) REFERENCES voucher_packages(id)
    )''');
    await db.execute('''CREATE TABLE voucher_requests (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      request_number TEXT NOT NULL UNIQUE,
      distributor_id INTEGER NOT NULL,
      status TEXT NOT NULL DEFAULT 'pending',
      request_note TEXT,
      review_note TEXT,
      requested_at TEXT NOT NULL,
      reviewed_at TEXT,
      reviewed_by INTEGER,
      FOREIGN KEY(distributor_id) REFERENCES distributors(id),
      FOREIGN KEY(reviewed_by) REFERENCES users(id)
    )''');
    await db.execute('''CREATE TABLE voucher_request_items (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      request_id INTEGER NOT NULL,
      package_id INTEGER NOT NULL,
      requested_quantity INTEGER NOT NULL,
      approved_quantity INTEGER,
      FOREIGN KEY(request_id) REFERENCES voucher_requests(id) ON DELETE CASCADE,
      FOREIGN KEY(package_id) REFERENCES voucher_packages(id)
    )''');
    await db.execute('CREATE INDEX idx_distributors_status ON distributors(status)');
    await db.execute('CREATE INDEX idx_voucher_requests_status ON voucher_requests(status)');

    await db.execute('''CREATE TABLE distributor_stock_movements (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      distributor_id INTEGER NOT NULL,
      package_id INTEGER NOT NULL,
      movement_type TEXT NOT NULL,
      quantity INTEGER NOT NULL CHECK(quantity > 0),
      reference_type TEXT,
      reference_id INTEGER,
      note TEXT,
      actor_user_id INTEGER NOT NULL,
      occurred_at TEXT NOT NULL,
      FOREIGN KEY(distributor_id) REFERENCES distributors(id),
      FOREIGN KEY(package_id) REFERENCES voucher_packages(id),
      FOREIGN KEY(actor_user_id) REFERENCES users(id)
    )''');
    await db.execute('''CREATE TABLE distributor_sales (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      distributor_id INTEGER NOT NULL,
      package_id INTEGER NOT NULL,
      quantity INTEGER NOT NULL CHECK(quantity > 0),
      unit_price_minor INTEGER NOT NULL CHECK(unit_price_minor >= 0),
      currency_code TEXT NOT NULL,
      note TEXT,
      sold_at TEXT NOT NULL,
      FOREIGN KEY(distributor_id) REFERENCES distributors(id),
      FOREIGN KEY(package_id) REFERENCES voucher_packages(id)
    )''');
    await db.execute('''CREATE TABLE distributor_account_entries (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      distributor_id INTEGER NOT NULL,
      entry_type TEXT NOT NULL,
      direction TEXT NOT NULL CHECK(direction IN ('debit','credit')),
      amount_minor INTEGER NOT NULL CHECK(amount_minor > 0),
      currency_code TEXT NOT NULL,
      reference_type TEXT,
      reference_id INTEGER,
      note TEXT,
      actor_user_id INTEGER NOT NULL,
      occurred_at TEXT NOT NULL,
      FOREIGN KEY(distributor_id) REFERENCES distributors(id),
      FOREIGN KEY(actor_user_id) REFERENCES users(id)
    )''');
    await db.execute('CREATE INDEX idx_stock_distributor_package ON distributor_stock_movements(distributor_id, package_id, occurred_at)');
    await db.execute('CREATE INDEX idx_sales_distributor_date ON distributor_sales(distributor_id, sold_at)');
    await db.execute('CREATE INDEX idx_account_distributor_date ON distributor_account_entries(distributor_id, occurred_at)');

    await db.execute('''CREATE TABLE vouchers (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      username TEXT NOT NULL COLLATE NOCASE UNIQUE,
      encrypted_password TEXT NOT NULL,
      encryption_nonce TEXT NOT NULL,
      encryption_mac TEXT NOT NULL,
      package_id INTEGER NOT NULL,
      distributor_id INTEGER NOT NULL,
      request_id INTEGER NOT NULL,
      package_snapshot_json TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'assigned',
      created_at TEXT NOT NULL,
      delivered_at TEXT NOT NULL,
      sold_at TEXT,
      activated_at TEXT,
      expires_at TEXT,
      router_stable_key TEXT,
      router_voucher_id TEXT,
      authentication_method TEXT,
      used_bytes INTEGER NOT NULL DEFAULT 0,
      used_seconds INTEGER NOT NULL DEFAULT 0,
      last_usage_at TEXT,
      enforcement_status TEXT NOT NULL DEFAULT 'not_provisioned',
      FOREIGN KEY(package_id) REFERENCES voucher_packages(id),
      FOREIGN KEY(distributor_id) REFERENCES distributors(id),
      FOREIGN KEY(request_id) REFERENCES voucher_requests(id)
    )''');
    await db.execute('CREATE INDEX idx_vouchers_distributor_status ON vouchers(distributor_id, status, package_id)');
    await db.execute('CREATE INDEX idx_vouchers_request ON vouchers(request_id)');
    await db.execute('CREATE INDEX idx_vouchers_router_status ON vouchers(router_stable_key, enforcement_status)');

    await db.execute('''CREATE TABLE sync_outbox (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      event_id TEXT NOT NULL UNIQUE,
      entity_type TEXT NOT NULL,
      entity_id TEXT NOT NULL,
      operation TEXT NOT NULL,
      payload_json TEXT NOT NULL,
      created_at TEXT NOT NULL,
      attempts INTEGER NOT NULL DEFAULT 0,
      last_error TEXT,
      delivered_at TEXT
    )''');
    await db.execute('CREATE INDEX idx_sync_outbox_pending ON sync_outbox(delivered_at, created_at)');
    await db.execute('''CREATE TABLE sync_cursors (
      peer_id TEXT PRIMARY KEY,
      last_received_event_id TEXT,
      last_success_at TEXT,
      updated_at TEXT NOT NULL
    )''');
    await db.execute('''CREATE TABLE sync_conflicts (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      event_id TEXT NOT NULL,
      entity_type TEXT NOT NULL,
      entity_id TEXT NOT NULL,
      local_payload_json TEXT NOT NULL,
      remote_payload_json TEXT NOT NULL,
      detected_at TEXT NOT NULL,
      resolution TEXT
    )''');
    await db.execute('''CREATE TABLE network_settings (
      setting_key TEXT PRIMARY KEY, setting_value TEXT NOT NULL, updated_at TEXT NOT NULL
    )''');
    await db.execute('''CREATE TABLE audit_log (
      id INTEGER PRIMARY KEY AUTOINCREMENT, actor_user_id INTEGER,
      action_key TEXT NOT NULL, target_type TEXT, target_id TEXT,
      details_json TEXT, occurred_at TEXT NOT NULL,
      FOREIGN KEY(actor_user_id) REFERENCES users(id)
    )''');
    await db.execute('''CREATE TABLE network_links (
      id INTEGER PRIMARY KEY AUTOINCREMENT, stable_key TEXT NOT NULL UNIQUE,
      source_device_key TEXT NOT NULL, target_device_key TEXT NOT NULL,
      link_type TEXT NOT NULL, probe_protocol TEXT NOT NULL DEFAULT 'tcp',
      management_address TEXT, interface_name TEXT, status TEXT NOT NULL DEFAULT 'unknown',
      last_probe_at TEXT, last_seen_at TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL,
      FOREIGN KEY(source_device_key) REFERENCES network_devices(stable_key),
      FOREIGN KEY(target_device_key) REFERENCES network_devices(stable_key),
      CHECK(source_device_key <> target_device_key)
    )''');
    await db.execute('CREATE INDEX idx_network_links_endpoints ON network_links(source_device_key, target_device_key)');
    await db.execute('''CREATE TABLE network_link_samples (
      id INTEGER PRIMARY KEY AUTOINCREMENT, link_stable_key TEXT NOT NULL,
      observed_at TEXT NOT NULL, reachable INTEGER NOT NULL, latency_ms REAL,
      packet_loss_percent REAL, jitter_ms REAL, rssi_dbm REAL, snr_db REAL,
      tx_rate_bps INTEGER, rx_rate_bps INTEGER, tx_bytes INTEGER, rx_bytes INTEGER,
      interface_state TEXT, detail TEXT,
      FOREIGN KEY(link_stable_key) REFERENCES network_links(stable_key) ON DELETE CASCADE
    )''');
    await db.execute('CREATE INDEX idx_link_samples_history ON network_link_samples(link_stable_key, observed_at)');

    await db.execute('CREATE INDEX idx_devices_parent ON network_devices(parent_stable_key)');
    await db.execute('CREATE INDEX idx_audit_occurred ON audit_log(occurred_at)');

    await db.insert('roles', {'role_key':'system_manager','display_name':'مدير النظام'});
    await db.insert('roles', {'role_key':'network_operator','display_name':'مشغل الشبكة'});
    await db.insert('roles', {'role_key':'distributor','display_name':'موزع الكروت'});

    const permissions = <String, String>{
      'network.devices.discover':'اكتشاف أجهزة الشبكة',
      'network.devices.configure':'إضافة أجهزة الشبكة وإعداد اتصالها',
      'network.devices.view':'عرض أجهزة الشبكة وحالتها',
      'network.devices.control':'تنفيذ أوامر الكتابة والتحكم على أجهزة الشبكة',
      'network.sessions.view':'عرض العملاء المتصلين',
      'network.sessions.disconnect':'فصل جلسة عميل',
      'vouchers.generate':'طلب أو توليد كروت الإنترنت',
      'vouchers.print':'طباعة كروت الإنترنت',
      'distributors.manage':'إدارة الموزعين',
      'distributors.review':'اعتماد طلبات الموزعين وإيقافهم',
      'distributors.packages.assign':'تحديد الباقات وحدود الموزعين',
      'distributors.requests.review':'مراجعة طلبات الكروت للموزعين',
      'vouchers.packages.manage':'إدارة تعريفات باقات الكروت',
      'distributors.requests.create':'إرسال طلبات الكروت للموزع',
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

    if (oldVersion < 3) {
      await db.execute('''CREATE TABLE distributors (
        id INTEGER PRIMARY KEY AUTOINCREMENT, user_id INTEGER NOT NULL UNIQUE,
        business_name TEXT NOT NULL, contact_name TEXT NOT NULL, phone TEXT NOT NULL,
        address TEXT, status TEXT NOT NULL DEFAULT 'pending', created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL, reviewed_at TEXT, reviewed_by INTEGER, review_note TEXT,
        FOREIGN KEY(user_id) REFERENCES users(id),
        FOREIGN KEY(reviewed_by) REFERENCES users(id)
      )''');
      await db.execute('''CREATE TABLE voucher_packages (
        id INTEGER PRIMARY KEY AUTOINCREMENT, package_name TEXT NOT NULL,
        data_mb INTEGER NOT NULL, duration_minutes INTEGER NOT NULL,
        validity_days INTEGER NOT NULL, price_minor INTEGER NOT NULL,
        currency_code TEXT NOT NULL, is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL, updated_at TEXT NOT NULL
      )''');
      await db.execute('''CREATE TABLE distributor_package_limits (
        distributor_id INTEGER NOT NULL, package_id INTEGER NOT NULL,
        max_cards_per_request INTEGER NOT NULL, daily_card_limit INTEGER,
        monthly_card_limit INTEGER, is_active INTEGER NOT NULL DEFAULT 1,
        PRIMARY KEY(distributor_id, package_id),
        FOREIGN KEY(distributor_id) REFERENCES distributors(id) ON DELETE CASCADE,
        FOREIGN KEY(package_id) REFERENCES voucher_packages(id)
      )''');
      await db.execute('''CREATE TABLE voucher_requests (
        id INTEGER PRIMARY KEY AUTOINCREMENT, request_number TEXT NOT NULL UNIQUE,
        distributor_id INTEGER NOT NULL, status TEXT NOT NULL DEFAULT 'pending',
        request_note TEXT, review_note TEXT, requested_at TEXT NOT NULL,
        reviewed_at TEXT, reviewed_by INTEGER,
        FOREIGN KEY(distributor_id) REFERENCES distributors(id),
        FOREIGN KEY(reviewed_by) REFERENCES users(id)
      )''');
      await db.execute('''CREATE TABLE voucher_request_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT, request_id INTEGER NOT NULL,
        package_id INTEGER NOT NULL, requested_quantity INTEGER NOT NULL,
        approved_quantity INTEGER,
        FOREIGN KEY(request_id) REFERENCES voucher_requests(id) ON DELETE CASCADE,
        FOREIGN KEY(package_id) REFERENCES voucher_packages(id)
      )''');
      await db.execute('CREATE INDEX idx_distributors_status ON distributors(status)');
      await db.execute('CREATE INDEX idx_voucher_requests_status ON voucher_requests(status)');
      const additions = <String, String>{
        'distributors.review':'اعتماد طلبات الموزعين وإيقافهم',
        'distributors.packages.assign':'تحديد الباقات وحدود الموزعين',
        'distributors.requests.review':'مراجعة طلبات الكروت للموزعين',
        'vouchers.packages.manage':'إدارة تعريفات باقات الكروت',
        'distributors.requests.create':'إرسال طلبات الكروت للموزع',
      };
      final batch = db.batch();
      for (final entry in additions.entries) {
        batch.insert('permissions', {'permission_key':entry.key,'description':entry.value});
        batch.insert('role_permissions', {'role_key':'system_manager','permission_key':entry.key});
      }
      await batch.commit(noResult: true);
    }

    if (oldVersion < 2) {
      await db.execute('''CREATE TABLE user_permissions (
        user_id INTEGER NOT NULL, permission_key TEXT NOT NULL,
        is_allowed INTEGER NOT NULL DEFAULT 1,
        PRIMARY KEY(user_id, permission_key),
        FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY(permission_key) REFERENCES permissions(permission_key)
      )''');
    }
    if (oldVersion < 4) {
      
          await db.execute('''CREATE TABLE distributor_stock_movements (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            distributor_id INTEGER NOT NULL,
            package_id INTEGER NOT NULL,
            movement_type TEXT NOT NULL,
            quantity INTEGER NOT NULL CHECK(quantity > 0),
            reference_type TEXT,
            reference_id INTEGER,
            note TEXT,
            actor_user_id INTEGER NOT NULL,
            occurred_at TEXT NOT NULL,
            FOREIGN KEY(distributor_id) REFERENCES distributors(id),
            FOREIGN KEY(package_id) REFERENCES voucher_packages(id),
            FOREIGN KEY(actor_user_id) REFERENCES users(id)
          )''');
          await db.execute('''CREATE TABLE distributor_sales (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            distributor_id INTEGER NOT NULL,
            package_id INTEGER NOT NULL,
            quantity INTEGER NOT NULL CHECK(quantity > 0),
            unit_price_minor INTEGER NOT NULL CHECK(unit_price_minor >= 0),
            currency_code TEXT NOT NULL,
            note TEXT,
            sold_at TEXT NOT NULL,
            FOREIGN KEY(distributor_id) REFERENCES distributors(id),
            FOREIGN KEY(package_id) REFERENCES voucher_packages(id)
          )''');
          await db.execute('''CREATE TABLE distributor_account_entries (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            distributor_id INTEGER NOT NULL,
            entry_type TEXT NOT NULL,
            direction TEXT NOT NULL CHECK(direction IN ('debit','credit')),
            amount_minor INTEGER NOT NULL CHECK(amount_minor > 0),
            currency_code TEXT NOT NULL,
            reference_type TEXT,
            reference_id INTEGER,
            note TEXT,
            actor_user_id INTEGER NOT NULL,
            occurred_at TEXT NOT NULL,
            FOREIGN KEY(distributor_id) REFERENCES distributors(id),
            FOREIGN KEY(actor_user_id) REFERENCES users(id)
          )''');
          await db.execute('CREATE INDEX idx_stock_distributor_package ON distributor_stock_movements(distributor_id, package_id, occurred_at)');
          await db.execute('CREATE INDEX idx_sales_distributor_date ON distributor_sales(distributor_id, sold_at)');
          await db.execute('CREATE INDEX idx_account_distributor_date ON distributor_account_entries(distributor_id, occurred_at)');
      
    }


    if (oldVersion < 5) {
      await db.execute('''CREATE TABLE vouchers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        username TEXT NOT NULL COLLATE NOCASE UNIQUE,
        encrypted_password TEXT NOT NULL,
        encryption_nonce TEXT NOT NULL,
        encryption_mac TEXT NOT NULL,
        package_id INTEGER NOT NULL,
        distributor_id INTEGER NOT NULL,
        request_id INTEGER NOT NULL,
        package_snapshot_json TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'assigned',
        created_at TEXT NOT NULL,
        delivered_at TEXT NOT NULL,
        sold_at TEXT,
        activated_at TEXT,
        expires_at TEXT,
        FOREIGN KEY(package_id) REFERENCES voucher_packages(id),
        FOREIGN KEY(distributor_id) REFERENCES distributors(id),
        FOREIGN KEY(request_id) REFERENCES voucher_requests(id)
      )''');
      await db.execute('CREATE INDEX idx_vouchers_distributor_status ON vouchers(distributor_id, status, package_id)');
      await db.execute('CREATE INDEX idx_vouchers_request ON vouchers(request_id)');
    }

    if (oldVersion < 7) {
      await db.execute('''CREATE TABLE sync_outbox (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        event_id TEXT NOT NULL UNIQUE,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        operation TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        created_at TEXT NOT NULL,
        attempts INTEGER NOT NULL DEFAULT 0,
        last_error TEXT,
        delivered_at TEXT
      )''');
      await db.execute('CREATE INDEX idx_sync_outbox_pending ON sync_outbox(delivered_at, created_at)');
      await db.execute('''CREATE TABLE sync_cursors (
        peer_id TEXT PRIMARY KEY,
        last_received_event_id TEXT,
        last_success_at TEXT,
        updated_at TEXT NOT NULL
      )''');
      await db.execute('''CREATE TABLE sync_conflicts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        event_id TEXT NOT NULL,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        local_payload_json TEXT NOT NULL,
        remote_payload_json TEXT NOT NULL,
        detected_at TEXT NOT NULL,
        resolution TEXT
      )''');
    }

    if (oldVersion < 6) {
      await db.execute("ALTER TABLE vouchers ADD COLUMN router_stable_key TEXT");
      await db.execute("ALTER TABLE vouchers ADD COLUMN router_voucher_id TEXT");
      await db.execute("ALTER TABLE vouchers ADD COLUMN authentication_method TEXT");
      await db.execute("ALTER TABLE vouchers ADD COLUMN used_bytes INTEGER NOT NULL DEFAULT 0");
      await db.execute("ALTER TABLE vouchers ADD COLUMN used_seconds INTEGER NOT NULL DEFAULT 0");
      await db.execute("ALTER TABLE vouchers ADD COLUMN last_usage_at TEXT");
      await db.execute("ALTER TABLE vouchers ADD COLUMN enforcement_status TEXT NOT NULL DEFAULT 'not_provisioned'");
      await db.execute('CREATE INDEX idx_vouchers_router_status ON vouchers(router_stable_key, enforcement_status)');
    }
    if (oldVersion < 9) {
      await db.insert('permissions', {
        'permission_key': 'network.devices.control',
        'description': 'تنفيذ أوامر الكتابة والتحكم على أجهزة الشبكة',
      });
      await db.insert('role_permissions', {
        'role_key': 'system_manager',
        'permission_key': 'network.devices.control',
      });
    }

    if (oldVersion < 8) {
    await db.execute('''CREATE TABLE network_links (
      id INTEGER PRIMARY KEY AUTOINCREMENT, stable_key TEXT NOT NULL UNIQUE,
      source_device_key TEXT NOT NULL, target_device_key TEXT NOT NULL,
      link_type TEXT NOT NULL, probe_protocol TEXT NOT NULL DEFAULT 'tcp',
      management_address TEXT, interface_name TEXT, status TEXT NOT NULL DEFAULT 'unknown',
      last_probe_at TEXT, last_seen_at TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL,
      FOREIGN KEY(source_device_key) REFERENCES network_devices(stable_key),
      FOREIGN KEY(target_device_key) REFERENCES network_devices(stable_key),
      CHECK(source_device_key <> target_device_key)
    )''');
    await db.execute('CREATE INDEX idx_network_links_endpoints ON network_links(source_device_key, target_device_key)');
    await db.execute('''CREATE TABLE network_link_samples (
      id INTEGER PRIMARY KEY AUTOINCREMENT, link_stable_key TEXT NOT NULL,
      observed_at TEXT NOT NULL, reachable INTEGER NOT NULL, latency_ms REAL,
      packet_loss_percent REAL, jitter_ms REAL, rssi_dbm REAL, snr_db REAL,
      tx_rate_bps INTEGER, rx_rate_bps INTEGER, tx_bytes INTEGER, rx_bytes INTEGER,
      interface_state TEXT, detail TEXT,
      FOREIGN KEY(link_stable_key) REFERENCES network_links(stable_key) ON DELETE CASCADE
    )''');
    await db.execute('CREATE INDEX idx_link_samples_history ON network_link_samples(link_stable_key, observed_at)');
    }
  }
}
