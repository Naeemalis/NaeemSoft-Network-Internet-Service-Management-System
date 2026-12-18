import 'dart:convert';

import 'package:flutter/material.dart';
import '../../data/local/app_database.dart';
import 'router_credential_vault.dart';
import '../../network/adapters/router_adapter_registry.dart';
import '../auth/auth_repository.dart';

class RouterProfilesScreen extends StatefulWidget {
  const RouterProfilesScreen({super.key, required this.actor, this.adapterRegistry});
  final AuthenticatedUser actor;
  final RouterAdapterRegistry? adapterRegistry;

  @override
  State<RouterProfilesScreen> createState() => _RouterProfilesScreenState();
}

class _RouterProfilesScreenState extends State<RouterProfilesScreen> {
  final _db = AppDatabase.instance;
  final _credentialVault = const RouterCredentialVault();
  // Drivers are injected by the application composition root; no generic fallback exists.
  late final RouterAdapterRegistry _adapterRegistry = widget.adapterRegistry ?? RouterAdapterRegistry();
  late Future<List<Map<String, Object?>>> _routers;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _routers = _loadRouters();
  }

  Future<List<Map<String, Object?>>> _loadRouters() async {
    if (!widget.actor.can('network.devices.view') &&
        !widget.actor.can('network.devices.configure')) {
      throw StateError('ليست لديك صلاحية عرض أجهزة الشبكة.');
    }
    final db = await _db.database;
    return db.query('network_devices',
      where: "device_type = 'router'",
      orderBy: 'created_at DESC');
  }

  Future<void> _addRouter() async {
    final formKey = GlobalKey<FormState>();
    final vendor = TextEditingController();
    final model = TextEditingController();
    final address = TextEditingController();
    final port = TextEditingController(text: '443');
    final username = TextEditingController();
    final password = TextEditingController();
    String protocol = 'https';
    String authMethod = 'hotspot';
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('إضافة راوتر أو خادم مصادقة'),
          content: SizedBox(
            width: 440,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextFormField(controller: vendor,
                    decoration: const InputDecoration(labelText: 'الشركة المصنّعة'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'أدخل الشركة' : null),
                  TextFormField(controller: model,
                    decoration: const InputDecoration(labelText: 'الموديل'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'أدخل الموديل' : null),
                  TextFormField(controller: address,
                    decoration: const InputDecoration(labelText: 'عنوان IP أو اسم المضيف'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'أدخل عنوان الجهاز' : null),
                  TextFormField(controller: port,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'منفذ الاتصال'),
                    validator: (v) {
                      final value = int.tryParse(v ?? '');
                      return value == null || value < 1 || value > 65535
                        ? 'المنفذ يجب أن يكون بين 1 و65535' : null;
                    }),
                  DropdownButtonFormField<String>(
                    value: protocol,
                    decoration: const InputDecoration(labelText: 'بروتوكول الإدارة المتوقع'),
                    items: const [
                      DropdownMenuItem(value: 'https', child: Text('HTTPS')),
                      DropdownMenuItem(value: 'api', child: Text('API')),
                      DropdownMenuItem(value: 'ssh', child: Text('SSH')),
                    ],
                    onChanged: (v) => setDialogState(() => protocol = v ?? 'https')),
                  DropdownButtonFormField<String>(
                    value: authMethod,
                    decoration: const InputDecoration(labelText: 'طريقة مصادقة العملاء'),
                    items: const [
                      DropdownMenuItem(value: 'hotspot', child: Text('Hotspot')),
                      DropdownMenuItem(value: 'pppoe', child: Text('PPPoE')),
                      DropdownMenuItem(value: 'both', child: Text('Hotspot و PPPoE معاً')),
                    ],
                    onChanged: (v) => setDialogState(() => authMethod = v ?? 'hotspot')),
                  TextFormField(controller: username,
                    decoration: const InputDecoration(labelText: 'اسم مستخدم الإدارة'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'أدخل اسم المستخدم' : null),
                  TextFormField(controller: password, obscureText: true,
                    decoration: const InputDecoration(labelText: 'كلمة مرور الإدارة'),
                    validator: (v) => v == null || v.isEmpty ? 'أدخل كلمة المرور' : null),
                  const SizedBox(height: 12),
                  const Text(
                    'هذه الخطوة تحفظ إعدادات الجهاز فقط. لن يتم الاتصال بالراوتر أو تغيير إعداداته حتى يتوفر موصل مجرّب لهذا الموديل.',
                    style: TextStyle(fontSize: 12)),
                ]),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(dialogContext),
              child: const Text('إلغاء')),
            FilledButton(
              onPressed: saving ? null : () async {
                if (!formKey.currentState!.validate()) return;
                setDialogState(() => saving = true);
                try {
                  await _saveRouter(
                    vendor: vendor.text.trim(), model: model.text.trim(),
                    address: address.text.trim(), port: int.parse(port.text),
                    protocol: protocol, authMethod: authMethod,
                    username: username.text.trim(), password: password.text);
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                  if (mounted) setState(_reload);
                  if (mounted) ScaffoldMessenger.of(this.context).showSnackBar(
                    const SnackBar(content: Text('تم حفظ إعدادات الجهاز بأمان. لم يتم اختباره أو الاتصال به.')));
                } catch (error) {
                  setDialogState(() => saving = false);
                  if (dialogContext.mounted) ScaffoldMessenger.of(dialogContext).showSnackBar(
                    SnackBar(content: Text('تعذر الحفظ: $error')));
                }
              },
              child: Text(saving ? 'جارٍ الحفظ...' : 'حفظ الإعدادات')),
          ],
        ),
      ),
    );
    vendor.dispose();
    model.dispose();
    address.dispose();
    port.dispose();
    username.dispose();
    password.dispose();
  }

  Future<void> _saveRouter({
    required String vendor,
    required String model,
    required String address,
    required int port,
    required String protocol,
    required String authMethod,
    required String username,
    required String password,
  }) async {
    if (widget.actor.roleKey != 'system_manager' ||
        !widget.actor.can('network.devices.configure')) {
      throw StateError('ليست لديك صلاحية إعداد أجهزة الشبكة.');
    }
    final db = await _db.database;
    final now = DateTime.now().toUtc().toIso8601String();
    final stableKey = 'router_${DateTime.now().microsecondsSinceEpoch}';
    final credentialReference = 'naeemsoft.router.credentials.$stableKey';
    await _credentialVault.write(
      reference: credentialReference, username: username, password: password);
    try {
      await db.transaction((txn) async {
        final deviceId = await txn.insert('network_devices', {
          'stable_key': stableKey,
          'display_name': '$vendor $model',
          'vendor': vendor,
          'model': model,
          'device_type': 'router',
          'management_address': address,
          'discovery_method': 'manager_configured',
          'status': 'unknown',
          'credential_reference': credentialReference,
          'created_at': now,
          'updated_at': now,
        });
        await txn.insert('network_settings', {
          'setting_key': 'router_profile_$stableKey',
          'setting_value': jsonEncode({
            'port': port, 'protocol': protocol, 'auth_method': authMethod,
          }),
          'updated_at': now,
        });
        await txn.insert('audit_log', {
          'actor_user_id': widget.actor.id,
          'action_key': 'network.router_profile.created',
          'target_type': 'network_device',
          'target_id': deviceId.toString(),
          'details_json': jsonEncode({
            'vendor': vendor, 'model': model, 'address': address,
            'port': port, 'protocol': protocol, 'auth_method': authMethod,
          }),
          'occurred_at': now,
        });
      });
    } catch (_) {
      await _credentialVault.delete(credentialReference);
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(title: const Text('أجهزة الراوتر والمصادقة')),
      floatingActionButton: widget.actor.roleKey == 'system_manager' &&
          widget.actor.can('network.devices.configure')
        ? FloatingActionButton.extended(
            onPressed: _addRouter,
            icon: const Icon(Icons.add),
            label: const Text('إضافة جهاز'))
        : null,
      body: FutureBuilder<List<Map<String, Object?>>>(
        future: _routers,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) return Center(child: Text(snapshot.error.toString()));
          final routers = snapshot.data ?? [];
          if (routers.isEmpty) return const Center(
            child: Text('لم تتم إضافة أجهزة راوتر أو خوادم مصادقة بعد.'));
          return RefreshIndicator(
            onRefresh: () async => setState(_reload),
            child: ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: routers.length,
              separatorBuilder: (_, __) => const SizedBox(height: 6),
              itemBuilder: (context, index) {
                final router = routers[index];
                final vendor = router['vendor'] as String? ?? '';
                final model = router['model'] as String? ?? '';
                final stableKey = router['stable_key'] as String? ?? '';
                final driver = _adapterRegistry.resolve(
                  vendor: vendor,
                  model: model,
                  deviceId: stableKey,
                );
                return Card(child: ListTile(
                  leading: const Icon(Icons.router_outlined),
                  title: Text(router['display_name'] as String? ?? 'جهاز شبكة'),
                  subtitle: Text(
                    '${router['management_address']} · $vendor · '
                    '${driver.supported ? 'موصل مسجل؛ لم يُختبر الاتصال بعد' : driver.reason}'),
                  trailing: Icon(
                    driver.supported ? Icons.extension_outlined : Icons.warning_amber_outlined,
                    color: driver.supported ? Colors.green : Colors.orange,
                  ),
                ));
              },
            ),
          );
        },
      ),
    ),
  );
}
