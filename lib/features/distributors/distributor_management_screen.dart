import 'package:flutter/material.dart';

import '../auth/auth_repository.dart';
import 'distributor_management_repository.dart';

class DistributorManagementScreen extends StatefulWidget {
  const DistributorManagementScreen({super.key, required this.actor});
  final AuthenticatedUser actor;
  @override
  State<DistributorManagementScreen> createState() => _DistributorManagementScreenState();
}

class _DistributorManagementScreenState extends State<DistributorManagementScreen>
    with SingleTickerProviderStateMixin {
  final _repo = DistributorManagementRepository();
  late final TabController _tabs;
  late Future<List<DistributorRecord>> _distributors;
  late Future<List<Map<String, Object?>>> _requests;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _reload();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  void _reload() {
    _distributors = _repo.listDistributors(widget.actor);
    _requests = _repo.listVoucherRequests(widget.actor);
  }

  Future<void> _createDistributor() async {
    final created = await showDialog<bool>(context: context,
      builder: (_) => _CreateDistributorDialog(repository: _repo, actor: widget.actor));
    if (created == true && mounted) setState(_reload);
  }

  Future<void> _review(DistributorRecord d, bool approve) async {
    final note = TextEditingController();
    final confirmed = await showDialog<bool>(context: context, builder: (context) =>
      AlertDialog(
        title: Text(approve ? 'اعتماد الموزع' : 'رفض طلب الموزع'),
        content: TextField(controller: note, maxLines: 3,
          decoration: const InputDecoration(labelText: 'ملاحظة (اختيارية)')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true),
            child: Text(approve ? 'اعتماد' : 'رفض')),
        ],
      ));
    if (confirmed != true) { note.dispose(); return; }
    try {
      await _repo.reviewDistributor(actor: widget.actor, distributorId: d.id,
        approve: approve, note: note.text);
      if (mounted) setState(_reload);
    } catch (e) { _showError(e); }
    note.dispose();
  }

  Future<void> _suspend(DistributorRecord d) async {
    try {
      await _repo.setDistributorSuspended(actor: widget.actor,
        distributorId: d.id, suspended: d.status != 'suspended');
      if (mounted) setState(_reload);
    } catch (e) { _showError(e); }
  }

  Future<void> _reviewRequest(Map<String, Object?> request, bool approve) async {
    final id = request['id'] as int;
    try {
      await _repo.reviewVoucherRequest(actor: widget.actor, requestId: id,
        approve: approve);
      if (mounted) setState(_reload);
    } catch (e) { _showError(e); }
  }

  void _showError(Object error) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(error.toString())));
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('إدارة الموزعين والكروت'),
        bottom: TabBar(controller: _tabs, tabs: const [
          Tab(text: 'الموزعون'), Tab(text: 'طلبات الكروت'),
        ]),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createDistributor,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('إضافة موزع'),
      ),
      body: TabBarView(controller: _tabs, children: [
        FutureBuilder<List<DistributorRecord>>(
          future: _distributors,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting)
              return const Center(child: CircularProgressIndicator());
            if (snapshot.hasError) return Center(child: Text(snapshot.error.toString()));
            final list = snapshot.data ?? [];
            if (list.isEmpty) return const Center(child: Text('لا يوجد موزعون بعد.'));
            return ListView.separated(
              padding: const EdgeInsets.all(12), itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final d = list[index];
                final pending = d.status == 'pending';
                final suspended = d.status == 'suspended';
                final label = switch (d.status) {
                  'pending' => 'بانتظار الاعتماد',
                  'approved' => 'معتمد',
                  'rejected' => 'مرفوض',
                  'suspended' => 'موقوف',
                  _ => d.status,
                };
                return Card(child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d.businessName, style: Theme.of(context).textTheme.titleMedium),
                    Text('المسؤول: ${d.contactName} · الهاتف: ${d.phone}'),
                    Text('الدخول: ${d.username} · الحالة: $label'),
                    if (pending) Wrap(spacing: 8, children: [
                      FilledButton.icon(onPressed: () => _review(d, true),
                        icon: const Icon(Icons.check), label: const Text('اعتماد')),
                      OutlinedButton.icon(onPressed: () => _review(d, false),
                        icon: const Icon(Icons.close), label: const Text('رفض')),
                    ]),
                    if (!pending && d.status != 'rejected')
                      Align(alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () => _suspend(d),
                          icon: Icon(suspended ? Icons.lock_open : Icons.block),
                          label: Text(suspended ? 'إعادة التفعيل' : 'إيقاف الموزع'),
                        )),
                  ]),
                ));
              },
            );
          },
        ),
        FutureBuilder<List<Map<String, Object?>>>(
          future: _requests,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting)
              return const Center(child: CircularProgressIndicator());
            if (snapshot.hasError) return Center(child: Text(snapshot.error.toString()));
            final list = snapshot.data ?? [];
            if (list.isEmpty) return const Center(child: Text('لا توجد طلبات كروت.'));
            return ListView.separated(
              padding: const EdgeInsets.all(12), itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final r = list[index];
                final pending = r['status'] == 'pending';
                return Card(child: ListTile(
                  title: Text('${r['request_number']} · ${r['business_name'] ?? ''}'),
                  subtitle: Text('الكمية المطلوبة: ${r['requested_total']} · الحالة: ${r['status']}'),
                  isThreeLine: true,
                  trailing: pending ? PopupMenuButton<String>(
                    onSelected: (v) => _reviewRequest(r, v == 'approve'),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'approve', child: Text('موافقة')),
                      PopupMenuItem(value: 'reject', child: Text('رفض')),
                    ],
                  ) : const Icon(Icons.receipt_long),
                ));
              },
            );
          },
        ),
      ]),
    ),
  );
}

class _CreateDistributorDialog extends StatefulWidget {
  const _CreateDistributorDialog({required this.repository, required this.actor});
  final DistributorManagementRepository repository;
  final AuthenticatedUser actor;
  @override
  State<_CreateDistributorDialog> createState() => _CreateDistributorDialogState();
}

class _CreateDistributorDialogState extends State<_CreateDistributorDialog> {
  final _form = GlobalKey<FormState>();
  final _business = TextEditingController();
  final _contact = TextEditingController();
  final _phone = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _address = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _business.dispose(); _contact.dispose(); _phone.dispose();
    _username.dispose(); _password.dispose(); _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await widget.repository.createDistributor(actor: widget.actor,
        businessName: _business.text, contactName: _contact.text,
        phone: _phone.text, username: _username.text,
        password: _password.text, address: _address.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Widget _field(TextEditingController c, String label, {bool secret = false, int min = 1}) =>
    TextFormField(controller: c, obscureText: secret,
      decoration: InputDecoration(labelText: label),
      validator: (v) => v == null || v.trim().length < min
        ? 'الحد الأدنى $min' : null);

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('تسجيل موزع جديد - بانتظار الاعتماد'),
    content: SizedBox(width: 440, child: Form(key: _form,
      child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        _field(_business, 'اسم المؤسسة/الموزع'),
        _field(_contact, 'اسم المسؤول'),
        _field(_phone, 'رقم الهاتف'),
        _field(_username, 'اسم الدخول', min: 3),
        _field(_password, 'كلمة المرور المؤقتة', secret: true, min: 12),
        _field(_address, 'العنوان (اختياري)'),
      ])))),
    actions: [
      TextButton(onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('إلغاء')),
      FilledButton(onPressed: _busy ? null : _save,
        child: _busy ? const CircularProgressIndicator() : const Text('تسجيل الطلب')),
    ],
  );
}
