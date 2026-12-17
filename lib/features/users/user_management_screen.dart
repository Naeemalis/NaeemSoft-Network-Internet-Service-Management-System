import 'package:flutter/material.dart';
import '../auth/auth_repository.dart';
import 'user_management_repository.dart';

class UserManagementScreen extends StatefulWidget {
  const UserManagementScreen({super.key, required this.actor});
  final AuthenticatedUser actor;
  @override
  State<UserManagementScreen> createState() => _UserManagementScreenState();
}

class _UserManagementScreenState extends State<UserManagementScreen> {
  final _repo = UserManagementRepository();
  late Future<List<ManagedAccount>> _accounts;
  @override
  void initState() { super.initState(); _reload(); }
  void _reload() { _accounts = _repo.listAccounts(widget.actor); }

  Future<void> _create() async {
    final catalog = await _repo.getPermissionCatalog(widget.actor);
    if (!mounted) return;
    final saved = await showDialog<bool>(context: context, builder: (_) =>
      _CreateAccountDialog(repository: _repo, actor: widget.actor, catalog: catalog));
    if (saved == true && mounted) setState(_reload);
  }

  Future<void> _permissions(ManagedAccount account) async {
    final catalog = await _repo.getPermissionCatalog(widget.actor);
    if (!mounted) return;
    final saved = await showDialog<bool>(context: context, builder: (_) =>
      _PermissionDialog(title: 'صلاحيات ' + account.displayName,
        catalog: catalog, initial: account.permissions,
        onSave: (items) => _repo.setAccountPermissions(
          actor: widget.actor, userId: account.id, permissions: items)));
    if (saved == true && mounted) setState(_reload);
  }

  Future<void> _toggle(ManagedAccount account) async {
    try {
      await _repo.setAccountActive(actor: widget.actor, userId: account.id,
        isActive: !account.isActive);
      if (mounted) setState(_reload);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())));
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(title: const Text('إدارة المستخدمين والصلاحيات')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create, icon: const Icon(Icons.person_add_alt_1),
        label: const Text('إضافة مستخدم')),
      body: FutureBuilder<List<ManagedAccount>>(
        future: _accounts,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting)
            return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError)
            return Center(child: Text('تعذر تحميل الحسابات: ' + snapshot.error.toString()));
          final accounts = snapshot.data ?? [];
          if (accounts.isEmpty) return const Center(child: Text('لا توجد حسابات مستخدمين.'));
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
            itemCount: accounts.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final account = accounts[index];
              final manager = account.roleKey == 'system_manager';
              final roleName = UserManagementRepository.assignableRoles[account.roleKey] ?? 'مدير النظام';
              final status = account.isActive ? 'نشط' : 'موقوف';
              return Card(child: ListTile(
                leading: CircleAvatar(child: Icon(manager ? Icons.admin_panel_settings :
                  account.roleKey == 'distributor' ? Icons.storefront : Icons.router)),
                title: Text(account.displayName),
                subtitle: Text(account.username + ' · ' + roleName + '\n' + status +
                  (manager ? '' : ' · ' + account.permissions.length.toString() + ' صلاحية')),
                isThreeLine: true,
                trailing: manager ? const Icon(Icons.lock_outline) :
                  PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'permissions') _permissions(account);
                      if (value == 'toggle') _toggle(account);
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: 'permissions', child: Text('تعديل الصلاحيات')),
                      PopupMenuItem(value: 'toggle', child: Text(
                        account.isActive ? 'إيقاف الحساب' : 'تفعيل الحساب')),
                    ]),
              ));
            },
          );
        },
      ),
    ),
  );
}

class _CreateAccountDialog extends StatefulWidget {
  const _CreateAccountDialog({required this.repository, required this.actor, required this.catalog});
  final UserManagementRepository repository;
  final AuthenticatedUser actor;
  final List<Map<String, String>> catalog;
  @override
  State<_CreateAccountDialog> createState() => _CreateAccountDialogState();
}

class _CreateAccountDialogState extends State<_CreateAccountDialog> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _name = TextEditingController();
  final _password = TextEditingController();
  final Set<String> _permissions = {};
  String _role = 'network_operator';
  bool _saving = false;
  @override
  void dispose() { _username.dispose(); _name.dispose(); _password.dispose(); super.dispose(); }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await widget.repository.createAccount(actor: widget.actor,
        username: _username.text, displayName: _name.text, password: _password.text,
        roleKey: _role, permissions: _permissions);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('إنشاء حساب مستخدم'),
    content: SizedBox(width: 440, child: Form(key: _form, child: SingleChildScrollView(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'الاسم الظاهر'),
          validator: (v) => v == null || v.trim().isEmpty ? 'أدخل الاسم' : null),
        TextFormField(controller: _username, decoration: const InputDecoration(labelText: 'اسم الدخول'),
          validator: (v) => v == null || v.trim().length < 3 ? 'ثلاثة أحرف على الأقل' : null),
        TextFormField(controller: _password, obscureText: true,
          decoration: const InputDecoration(labelText: 'كلمة المرور المؤقتة'),
          validator: (v) => v == null || v.length < 12 ? '12 حرفاً على الأقل' : null),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(value: _role,
          decoration: const InputDecoration(labelText: 'نوع الحساب'),
          items: UserManagementRepository.assignableRoles.entries.map((e) =>
            DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
          onChanged: (v) => setState(() => _role = v ?? _role)),
        const Divider(height: 24),
        const Align(alignment: Alignment.centerRight, child: Text('الصلاحيات الممنوحة')),
        ...widget.catalog.map((item) {
          final key = item['key']!;
          return CheckboxListTile(dense: true, contentPadding: EdgeInsets.zero,
            title: Text(item['description']!), value: _permissions.contains(key),
            onChanged: (checked) => setState(() {
              if (checked == true) { _permissions.add(key); } else { _permissions.remove(key); }
            }));
        }),
      ])))),
    actions: [
      TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('إلغاء')),
      FilledButton(onPressed: _saving ? null : _save,
        child: _saving ? const SizedBox(width: 18, height: 18,
          child: CircularProgressIndicator(strokeWidth: 2)) : const Text('حفظ الحساب')),
    ],
  );
}

class _PermissionDialog extends StatefulWidget {
  const _PermissionDialog({required this.title, required this.catalog, required this.initial, required this.onSave});
  final String title;
  final List<Map<String, String>> catalog;
  final Set<String> initial;
  final Future<void> Function(Set<String>) onSave;
  @override
  State<_PermissionDialog> createState() => _PermissionDialogState();
}

class _PermissionDialogState extends State<_PermissionDialog> {
  late final Set<String> _selected = {...widget.initial};
  bool _saving = false;
  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.onSave(_selected);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(width: 420, child: SingleChildScrollView(child: Column(
      mainAxisSize: MainAxisSize.min,
      children: widget.catalog.map((item) {
        final key = item['key']!;
        return CheckboxListTile(dense: true, contentPadding: EdgeInsets.zero,
          title: Text(item['description']!), value: _selected.contains(key),
          onChanged: _saving ? null : (checked) => setState(() {
            if (checked == true) { _selected.add(key); } else { _selected.remove(key); }
          }));
      }).toList()))),
    actions: [
      TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('إلغاء')),
      FilledButton(onPressed: _saving ? null : _save, child: const Text('حفظ الصلاحيات')),
    ],
  );
}
