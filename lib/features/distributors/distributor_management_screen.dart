import 'package:flutter/material.dart';

import '../auth/auth_repository.dart';
import 'distributor_management_repository.dart';
import 'voucher_inventory_screen.dart';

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
  late Future<List<VoucherPackageRecord>> _packages;
  late Future<List<DistributorRecord>> _distributors;
  late Future<List<Map<String, Object?>>> _requests;
  late Future<List<Map<String, Object?>>> _stock;
  late Future<List<Map<String, Object?>>> _accounts;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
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
    _packages = _repo.listPackages(widget.actor);
    _stock = _repo.listDistributorStock(widget.actor);
    _accounts = _repo.listDistributorAccount(widget.actor);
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

  Future<void> _createPackage() async {
    final saved = await showDialog<bool>(context: context,
      builder: (_) => _CreatePackageDialog(repository: _repo, actor: widget.actor));
    if (saved == true && mounted) setState(_reload);
  }

  Future<void> _assignPackage() async {
    final distributors = await _repo.listDistributors(widget.actor);
    final packages = await _repo.listPackages(widget.actor);
    if (!mounted) return;
    final approved = distributors.where((d) => d.status == 'approved').toList();
    if (approved.isEmpty || packages.isEmpty) {
      _showError(StateError('اعتمد موزعاً وأنشئ باقة أولاً.'));
      return;
    }
    final saved = await showDialog<bool>(context: context,
      builder: (_) => _AssignPackageDialog(repository: _repo, actor: widget.actor,
        distributors: approved, packages: packages));
    if (saved == true && mounted) setState(_reload);
  }


  Future<void> _recordAccountEntry() async {
    final distributors = await _repo.listDistributors(widget.actor);
    final eligible = distributors.where((d) => d.status == 'approved' || d.status == 'suspended').toList();
    if (eligible.isEmpty) { _showError(StateError('لا يوجد موزع مسجل لإضافة قيد مالي.')); return; }
    final amount = TextEditingController();
    final currency = TextEditingController(text: 'DJF');
    final note = TextEditingController();
    int? selectedDistributor = eligible.first.id;
    String entryType = 'charge';
    String direction = 'debit';
    final confirmed = await showDialog<bool>(context: context, builder: (dialogContext) =>
      StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
        title: const Text('تسجيل حركة مالية للموزع'),
        content: SizedBox(width: 420, child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<int>(
              value: selectedDistributor,
              decoration: const InputDecoration(labelText: 'الموزع'),
              items: eligible.map((d) => DropdownMenuItem(value: d.id,
                child: Text(d.businessName))).toList(),
              onChanged: (value) => setDialogState(() => selectedDistributor = value)),
            DropdownButtonFormField<String>(
              value: entryType,
              decoration: const InputDecoration(labelText: 'نوع الحركة'),
              items: const [
                DropdownMenuItem(value: 'charge', child: Text('استحقاق على الموزع')),
                DropdownMenuItem(value: 'payment', child: Text('دفعة من الموزع')),
                DropdownMenuItem(value: 'adjustment', child: Text('تسوية')),
              ],
              onChanged: (value) => setDialogState(() {
                entryType = value ?? 'charge';
                direction = entryType == 'payment' ? 'credit' : 'debit';
              })),
            DropdownButtonFormField<String>(
              value: direction,
              decoration: const InputDecoration(labelText: 'اتجاه القيد'),
              items: const [
                DropdownMenuItem(value: 'debit', child: Text('مدين — يزيد المستحق')),
                DropdownMenuItem(value: 'credit', child: Text('دائن — يخفض المستحق')),
              ],
              onChanged: (value) => setDialogState(() => direction = value ?? 'debit')),
            TextField(controller: amount, keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'المبلغ بأصغر وحدة نقدية')),
            TextField(controller: currency,
              decoration: const InputDecoration(labelText: 'رمز العملة')),
            TextField(controller: note,
              decoration: const InputDecoration(labelText: 'البيان / رقم الإيصال')),
          ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('حفظ القيد')),
        ],
      )));
    if (confirmed == true && selectedDistributor != null) {
      try {
        final value = int.tryParse(amount.text.trim());
        if (value == null || value <= 0) throw ArgumentError('أدخل مبلغًا صحيحًا أكبر من صفر.');
        await _repo.recordDistributorAccountEntry(actor: widget.actor,
          distributorId: selectedDistributor!, entryType: entryType,
          direction: direction, amountMinor: value, currencyCode: currency.text,
          note: note.text);
        if (mounted) setState(_reload);
      } catch (e) { _showError(e); }
    }
    amount.dispose(); currency.dispose(); note.dispose();
  }

  Future<void> _deliverRequest(Map<String, Object?> request) async {
    try {
      await _repo.deliverApprovedVoucherRequest(actor: widget.actor,
        requestId: request['id'] as int);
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
        actions: [IconButton(tooltip: 'هويات كروت الإنترنت', icon: const Icon(Icons.confirmation_number_outlined), onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => VoucherInventoryScreen(actor: widget.actor))))],
        bottom: TabBar(controller: _tabs, tabs: const [
          Tab(text: 'الموزعون'), Tab(text: 'الباقات'), Tab(text: 'طلبات الكروت'),
          Tab(text: 'المخزون والحسابات'),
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
        FutureBuilder<List<VoucherPackageRecord>>(
          future: _packages,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting)
              return const Center(child: CircularProgressIndicator());
            if (snapshot.hasError) return Center(child: Text(snapshot.error.toString()));
            final packages = snapshot.data ?? [];
            return Column(children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Expanded(child: OutlinedButton.icon(
                    onPressed: _createPackage,
                    icon: const Icon(Icons.add_box_outlined),
                    label: const Text('إنشاء باقة'),
                  )),
                  const SizedBox(width: 8),
                  Expanded(child: FilledButton.icon(
                    onPressed: _assignPackage,
                    icon: const Icon(Icons.assignment_ind_outlined),
                    label: const Text('تخصيص لموزع'),
                  )),
                ]),
              ),
              Expanded(child: packages.isEmpty
                ? const Center(child: Text('لا توجد باقات معرفة بعد.'))
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    itemCount: packages.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final p = packages[index];
                      return Card(child: ListTile(
                        title: Text(p.name),
                        subtitle: Text('${p.dataMb} MB · ${p.durationMinutes} دقيقة · صلاحية ${p.validityDays} يوم · ${p.priceMinor} ${p.currencyCode}'),
                      ));
                    },
                  )),
            ]);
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
                  ) : r['status'] == 'approved'
                    ? IconButton(tooltip: 'تسليم الكروت للموزع',
                        onPressed: () => _deliverRequest(r),
                        icon: const Icon(Icons.local_shipping_outlined))
                    : const Icon(Icons.receipt_long),
                ));
              },
            );
          },
        ),
              ListView(padding: const EdgeInsets.all(12), children: [
          Align(alignment: Alignment.centerLeft, child: FilledButton.icon(
            onPressed: _recordAccountEntry,
            icon: const Icon(Icons.add_card), label: const Text('تسجيل قيد مالي'))),
          const SizedBox(height: 12),
          Text('مخزون الكروت لدى الموزعين',
            style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          FutureBuilder<List<Map<String, Object?>>>(
            future: _stock,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting)
                return const LinearProgressIndicator();
              if (snapshot.hasError) return Text(snapshot.error.toString());
              final rows = snapshot.data ?? [];
              if (rows.isEmpty) return const Text('لا توجد حركات مخزون بعد.');
              return Column(children: rows.map((row) => Card(child: ListTile(
                title: Text('${row['business_name']} · ${row['package_name']}'),
                subtitle: Text('استلم: ${row['received_quantity']} · باع: ${row['sold_quantity']} · المتبقي: ${row['stock_balance']} كرت'),
              ))).toList());
            },
          ),
          const Divider(height: 28),
          Text('الأرصدة المالية للموزعين',
            style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          FutureBuilder<List<Map<String, Object?>>>(
            future: _accounts,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting)
                return const LinearProgressIndicator();
              if (snapshot.hasError) return Text(snapshot.error.toString());
              final rows = snapshot.data ?? [];
              if (rows.isEmpty) return const Text('لا توجد قيود مالية بعد.');
              return Column(children: rows.map((row) => Card(child: ListTile(
                title: Text(row['business_name'] as String),
                subtitle: Text('الاستحقاقات: ${row['charges_minor'] ?? 0} · المدفوع: ${row['payments_minor'] ?? 0} · الرصيد: ${row['balance_minor'] ?? 0} ${row['currency_code'] ?? '—'}'),
                leading: const Icon(Icons.account_balance_wallet_outlined),
              ))).toList());
            },
          ),
        ]),
      ]),
    ),
  );
}

class _CreatePackageDialog extends StatefulWidget {
  const _CreatePackageDialog({required this.repository, required this.actor});
  final DistributorManagementRepository repository;
  final AuthenticatedUser actor;
  @override
  State<_CreatePackageDialog> createState() => _CreatePackageDialogState();
}
class _CreatePackageDialogState extends State<_CreatePackageDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(), _data = TextEditingController(),
    _duration = TextEditingController(), _validity = TextEditingController(),
    _price = TextEditingController(), _currency = TextEditingController(text: 'DJF');
  bool _busy = false;
  @override
  void dispose() { _name.dispose(); _data.dispose(); _duration.dispose(); _validity.dispose(); _price.dispose(); _currency.dispose(); super.dispose(); }
  Widget _field(TextEditingController c, String label, {bool numeric = false}) =>
    TextFormField(controller: c, keyboardType: numeric ? TextInputType.number : TextInputType.text,
      decoration: InputDecoration(labelText: label),
      validator: (v) => v == null || v.trim().isEmpty ? 'هذا الحقل مطلوب' :
        numeric && int.tryParse(v.trim()) == null ? 'أدخل رقماً صحيحاً' : null);
  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await widget.repository.createPackage(actor: widget.actor, name: _name.text,
        dataMb: int.parse(_data.text), durationMinutes: int.parse(_duration.text),
        validityDays: int.parse(_validity.text), priceMinor: int.parse(_price.text),
        currencyCode: _currency.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) { if (mounted) { setState(() => _busy = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()))); } }
  }
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('تعريف باقة كروت'),
    content: SizedBox(width: 420, child: Form(key: _form, child: SingleChildScrollView(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        _field(_name, 'اسم الباقة'), _field(_data, 'حجم البيانات MB', numeric: true),
        _field(_duration, 'مدة الاستخدام بالدقائق', numeric: true),
        _field(_validity, 'فترة الصلاحية بالأيام', numeric: true),
        _field(_price, 'السعر بأصغر وحدة نقدية', numeric: true),
        _field(_currency, 'رمز العملة'),
      ])))),
    actions: [
      TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('إلغاء')),
      FilledButton(onPressed: _busy ? null : _save, child: _busy ? const CircularProgressIndicator() : const Text('حفظ الباقة')),
    ],
  );
}

class _AssignPackageDialog extends StatefulWidget {
  const _AssignPackageDialog({required this.repository, required this.actor, required this.distributors, required this.packages});
  final DistributorManagementRepository repository;
  final AuthenticatedUser actor;
  final List<DistributorRecord> distributors;
  final List<VoucherPackageRecord> packages;
  @override
  State<_AssignPackageDialog> createState() => _AssignPackageDialogState();
}
class _AssignPackageDialogState extends State<_AssignPackageDialog> {
  int? _distributor, _package;
  final _max = TextEditingController(text: '50'), _daily = TextEditingController(), _monthly = TextEditingController();
  bool _busy = false;
  @override
  void dispose() { _max.dispose(); _daily.dispose(); _monthly.dispose(); super.dispose(); }
  Future<void> _save() async {
    final max = int.tryParse(_max.text);
    final daily = _daily.text.trim().isEmpty ? null : int.tryParse(_daily.text);
    final monthly = _monthly.text.trim().isEmpty ? null : int.tryParse(_monthly.text);
    if (_distributor == null || _package == null || max == null ||
        (_daily.text.trim().isNotEmpty && daily == null) ||
        (_monthly.text.trim().isNotEmpty && monthly == null)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أكمل البيانات بأرقام صحيحة.')));
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.repository.assignPackageLimit(actor: widget.actor,
        distributorId: _distributor!, packageId: _package!,
        maxCardsPerRequest: max, dailyCardLimit: daily, monthlyCardLimit: monthly);
      if (mounted) Navigator.pop(context, true);
    } catch (e) { if (mounted) { setState(() => _busy = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()))); } }
  }
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('تخصيص باقة لموزع'),
    content: SizedBox(width: 420, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      DropdownButtonFormField<int>(value: _distributor, decoration: const InputDecoration(labelText: 'الموزع'),
        items: widget.distributors.map((d) => DropdownMenuItem(value: d.id, child: Text(d.businessName))).toList(),
        onChanged: (v) => setState(() => _distributor = v)),
      DropdownButtonFormField<int>(value: _package, decoration: const InputDecoration(labelText: 'الباقة'),
        items: widget.packages.map((p) => DropdownMenuItem(value: p.id, child: Text(p.name))).toList(),
        onChanged: (v) => setState(() => _package = v)),
      TextField(controller: _max, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الحد الأقصى لكل طلب')),
      TextField(controller: _daily, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الحد اليومي (اختياري)')),
      TextField(controller: _monthly, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الحد الشهري (اختياري)')),
    ]))),
    actions: [
      TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('إلغاء')),
      FilledButton(onPressed: _busy ? null : _save, child: _busy ? const CircularProgressIndicator() : const Text('تخصيص')),
    ],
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

  Widget _field(TextEditingController c, String label, {bool secret = false, int min = 1, bool optional = false}) =>
    TextFormField(controller: c, obscureText: secret,
      decoration: InputDecoration(labelText: label),
      validator: (v) => optional && (v == null || v.trim().isEmpty) ? null :
        (v == null || v.trim().length < min ? 'الحد الأدنى $min' : null));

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
        _field(_address, 'العنوان (اختياري)', optional: true),
      ])))),
    actions: [
      TextButton(onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('إلغاء')),
      FilledButton(onPressed: _busy ? null : _save,
        child: _busy ? const CircularProgressIndicator() : const Text('تسجيل الطلب')),
    ],
  );
}
