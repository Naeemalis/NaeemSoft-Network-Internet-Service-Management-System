import 'package:flutter/material.dart';
import '../auth/auth_repository.dart';
import 'distributor_management_repository.dart';
import 'voucher_inventory_screen.dart';

class DistributorPortalScreen extends StatefulWidget {
  const DistributorPortalScreen({super.key, required this.actor});
  final AuthenticatedUser actor;
  @override
  State<DistributorPortalScreen> createState() => _DistributorPortalScreenState();
}

class _DistributorPortalScreenState extends State<DistributorPortalScreen> {
  final _repo = DistributorManagementRepository();
  late Future<List<VoucherPackageRecord>> _packages;
  late Future<List<Map<String, Object?>>> _requests;
  late Future<List<Map<String, Object?>>> _stock;
  late Future<List<Map<String, Object?>>> _sales;
  late Future<List<Map<String, Object?>>> _account;
  final Map<int, TextEditingController> _quantities = {};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _packages = _repo.listPackages(widget.actor);
    _requests = _repo.listVoucherRequests(widget.actor);
    _stock = _repo.listDistributorStock(widget.actor);
    _sales = _repo.listDistributorSales(widget.actor);
    _account = _repo.listDistributorAccount(widget.actor);
  }

  @override
  void dispose() {
    for (final controller in _quantities.values) { controller.dispose(); }
    super.dispose();
  }


  Future<void> _recordSale(VoucherPackageRecord package) async {
    final quantity = TextEditingController();
    final unitPrice = TextEditingController(text: package.priceMinor.toString());
    final note = TextEditingController();
    final confirmed = await showDialog<bool>(context: context, builder: (dialogContext) =>
      AlertDialog(
        title: Text('تسجيل بيع: ${package.name}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: quantity, keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'الكمية المباعة')),
          TextField(controller: unitPrice, keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'سعر بيع الكرت بأصغر وحدة نقدية')),
          TextField(controller: note,
            decoration: const InputDecoration(labelText: 'ملاحظة (اختيارية)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('تسجيل البيع')),
        ],
      ));
    if (confirmed == true) {
      try {
        final qty = int.tryParse(quantity.text.trim());
        final price = int.tryParse(unitPrice.text.trim());
        if (qty == null || qty <= 0 || price == null || price < 0) {
          throw ArgumentError('أدخل كمية وسعرًا صحيحين.');
        }
        await _repo.recordDistributorSale(actor: widget.actor,
          packageId: package.id, quantity: qty, unitPriceMinor: price,
          currencyCode: package.currencyCode, note: note.text);
        if (mounted) setState(_reload);
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())));
      }
    }
    quantity.dispose();
    unitPrice.dispose();
    note.dispose();
  }

  Future<void> _submit() async {
    final quantities = <int, int>{};
    for (final entry in _quantities.entries) {
      final value = int.tryParse(entry.value.text.trim());
      if (value != null && value > 0) quantities[entry.key] = value;
    }
    if (quantities.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل كمية لباقة واحدة على الأقل.')));
      return;
    }
    setState(() => _busy = true);
    try {
      await _repo.submitVoucherRequest(actor: widget.actor, quantitiesByPackage: quantities);
      for (final controller in _quantities.values) { controller.clear(); }
      if (mounted) {
        setState(() { _busy = false; _reload(); });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم إرسال طلب الكروت إلى مدير الشبكة للمراجعة.')));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(title: const Text('بوابة موزع الكروت'), actions: [IconButton(tooltip: 'كروت الإنترنت', icon: const Icon(Icons.confirmation_number_outlined), onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => VoucherInventoryScreen(actor: widget.actor))))]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('الباقات المخصصة لحسابك', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        FutureBuilder<List<VoucherPackageRecord>>(
          future: _packages,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting)
              return const Center(child: CircularProgressIndicator());
            if (snapshot.hasError) return Text(snapshot.error.toString());
            final packages = snapshot.data ?? [];
            if (packages.isEmpty) return const Card(
              child: Padding(padding: EdgeInsets.all(16),
                child: Text('لم يخصص مدير الشبكة أي باقات لحسابك بعد.')));
            return Column(children: [
              ...packages.map((p) {
                _quantities.putIfAbsent(p.id, () => TextEditingController());
                return Card(child: ListTile(
                  title: Text(p.name),
                  subtitle: Text('${p.dataMb} MB · ${p.durationMinutes} دقيقة · ${p.validityDays} يوم · ${p.priceMinor} ${p.currencyCode}'),
                  trailing: SizedBox(width: 84, child: TextField(
                    controller: _quantities[p.id],
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    decoration: const InputDecoration(labelText: 'الكمية'),
                  )),
                ));
              }),
              const SizedBox(height: 8),
              SizedBox(width: double.infinity, child: FilledButton.icon(
                onPressed: _busy ? null : _submit,
                icon: const Icon(Icons.send),
                label: _busy ? const Text('جارٍ الإرسال...') : const Text('إرسال طلب الكروت'),
              )),
            ]);
          },
        ),
        const Divider(height: 32),
        Text('سجل طلباتي', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        FutureBuilder<List<Map<String, Object?>>>(
          future: _requests,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting)
              return const Center(child: CircularProgressIndicator());
            if (snapshot.hasError) return Text(snapshot.error.toString());
            final requests = snapshot.data ?? [];
            if (requests.isEmpty) return const Text('لا توجد طلبات سابقة.');
            return Column(children: requests.map((r) => Card(
              child: ListTile(
                title: Text(r['request_number'] as String),
                subtitle: Text('إجمالي الكروت: ${r['requested_total']} · الحالة: ${r['status']}'),
                trailing: const Icon(Icons.receipt_long),
              ),
            )).toList());
          },
        ),
        const Divider(height: 32),
        Text('مخزون الكروت لديك', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        FutureBuilder<List<Map<String, Object?>>>(
          future: _stock,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting)
              return const LinearProgressIndicator();
            if (snapshot.hasError) return Text(snapshot.error.toString());
            final rows = snapshot.data ?? [];
            if (rows.isEmpty) return const Text('لا يوجد مخزون مستلم حتى الآن.');
            return Column(children: rows.map((row) => Card(child: ListTile(
              title: Text(row['package_name'] as String),
              subtitle: Text('استلم: ${row['received_quantity']} · باع: ${row['sold_quantity']}'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('${row['stock_balance']} كرت'),
                IconButton(tooltip: 'تسجيل بيع', icon: const Icon(Icons.point_of_sale),
                  onPressed: () {
                    final package = VoucherPackageRecord(
                      id: row['package_id'] as int,
                      name: row['package_name'] as String,
                      dataMb: 0, durationMinutes: 0, validityDays: 0,
                      priceMinor: row['price_minor'] as int, currencyCode: row['currency_code'] as String);
                    _recordSale(package);
                  }),
              ]),
            ))).toList());
          },
        ),
        const Divider(height: 32),
        Text('مبيعاتك المسجلة', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        FutureBuilder<List<Map<String, Object?>>>(
          future: _sales,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting)
              return const LinearProgressIndicator();
            if (snapshot.hasError) return Text(snapshot.error.toString());
            final rows = snapshot.data ?? [];
            if (rows.isEmpty) return const Text('لم تسجل مبيعات بعد.');
            return Column(children: rows.map((row) => Card(child: ListTile(
              title: Text(row['package_name'] as String),
              subtitle: Text('الكمية: ${row['quantity']} · الإجمالي: ${row['total_minor']} ${row['currency_code']}'),
              trailing: const Icon(Icons.point_of_sale),
            ))).toList());
          },
        ),
        const Divider(height: 32),
        Text('حسابك لدى الشبكة', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        FutureBuilder<List<Map<String, Object?>>>(
          future: _account,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting)
              return const LinearProgressIndicator();
            if (snapshot.hasError) return Text(snapshot.error.toString());
            final rows = snapshot.data ?? [];
            if (rows.isEmpty) return const Text('لا توجد تسويات مالية مسجلة.');
            return Column(children: rows.map((row) => Card(child: ListTile(
              title: Text('الرصيد: ${row['balance_minor'] ?? 0} ${row['currency_code'] ?? '—'}'),
              subtitle: Text('الاستحقاقات: ${row['charges_minor'] ?? 0} · المدفوع: ${row['payments_minor'] ?? 0}'),
              leading: const Icon(Icons.account_balance_wallet_outlined),
            ))).toList());
          },
        ),
      ]),
    ),
  );
}
