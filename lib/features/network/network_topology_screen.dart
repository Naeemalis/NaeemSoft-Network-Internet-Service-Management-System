import 'dart:async';

import 'package:flutter/material.dart';

import '../auth/auth_repository.dart';
import 'network_topology_repository.dart';
import 'network_device_monitor.dart';
import 'network_links_screen.dart';
import 'network_subnet_discovery.dart';

class NetworkTopologyScreen extends StatefulWidget {
  const NetworkTopologyScreen({super.key, required this.actor});
  final AuthenticatedUser actor;

  @override
  State<NetworkTopologyScreen> createState() => _NetworkTopologyScreenState();
}

class _NetworkTopologyScreenState extends State<NetworkTopologyScreen> {
  final _repository = NetworkTopologyRepository();
  final _monitor = NetworkDeviceMonitor();
  final _subnetController = TextEditingController();
  final _discovery = NetworkSubnetDiscovery();
  final Map<String, DeviceMonitorResult> _monitorResults = {};
  Timer? _monitorTimer;
  bool _monitoring = false;
  bool _discovering = false;
  NetworkDiscoveryReport? _lastDiscoveryReport;
  DateTime? _lastMonitorAt;
  late Future<List<Map<String, Object?>>> _devices;

  static const _types = <String, String>{
    'router': 'راوتر رئيسي',
    'access_point': 'نقطة وصول',
    'wireless_bridge': 'جسر لاسلكي',
    'repeater': 'مكرر / مرحّل',
    'cpe': 'جهاز العميل CPE',
    'switch': 'مبدّل شبكة',
    'server': 'خادم',
    'unknown': 'غير محدد',
  };

  bool get _canConfigure =>
      widget.actor.roleKey == 'system_manager' &&
      widget.actor.can('network.devices.configure');

  @override
  void initState() {
    super.initState();
    _reload();
    _monitorTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (mounted && !_monitoring) _runMonitor(silent: true);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _runMonitor(silent: true);
    });
  }

  @override
  void dispose() {
    _monitorTimer?.cancel();
    _subnetController.dispose();
    super.dispose();
  }

  Future<void> _runMonitor({bool silent = false}) async {
    if (_monitoring) return;
    setState(() => _monitoring = true);
    try {
      final results = await _monitor.checkAll(widget.actor);
      if (!mounted) return;
      setState(() {
        _monitorResults..clear()..addEntries(results.map((r) => MapEntry(r.stableKey, r)));
        _lastMonitorAt = DateTime.now();
        _reload();
      });
      if (!silent && mounted) {
        final reachable = results.where((r) => r.reachable).length;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('اكتمل الفحص: $reachable من ${results.length} جهاز يستجيب من هذا الهاتف.')));
      }
    } catch (error) {
      if (!silent && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذرت مراقبة الأجهزة: $error')));
    } finally {
      if (mounted) setState(() => _monitoring = false);
    }
  }

  Future<void> _discoverSubnet() async {
    if (!_canConfigure || _discovering) return;
    setState(() => _discovering = true);
    try {
      final report = await _discovery.discover(
        actor: widget.actor, cidr: _subnetController.text,
      );
      if (!mounted) return;
      setState(() {
        _lastDiscoveryReport = report;
        _reload();
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('اكتمل فحص ${report.scannedAddresses} عنواناً؛ '
          'عُثر على ${report.discovered.length} جهاز يستجيب، '
          'وتم تحديث ${report.updatedExisting} جهاز مسجل.'),
      ));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر اكتشاف الشبكة: $error')),
      );
    } finally {
      if (mounted) setState(() => _discovering = false);
    }
  }

  void _reload() => _devices = _repository.listDevices(widget.actor);

  Future<void> _refresh() async {
    setState(_reload);
    await _devices;
  }

  Future<void> _editDevice(
    Map<String, Object?> device,
    List<Map<String, Object?>> allDevices,
  ) async {
    if (!_canConfigure) return;
    final key = device['stable_key'] as String;
    final name = TextEditingController(text: device['display_name'] as String? ?? '');
    final vendor = TextEditingController(text: device['vendor'] as String? ?? '');
    final model = TextEditingController(text: device['model'] as String? ?? '');
    final formKey = GlobalKey<FormState>();
    var type = _types.containsKey(device['device_type'])
        ? device['device_type'] as String : 'unknown';
    final possibleParents = allDevices.where((d) => d['stable_key'] != key).toList();
    final existingParent = device['parent_stable_key'] as String?;
    var parent = possibleParents.any((d) => d['stable_key'] == existingParent)
        ? existingParent : null;
    var saving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('تعديل وربط الجهاز'),
          content: SizedBox(
            width: 480,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextFormField(controller: name,
                    decoration: const InputDecoration(labelText: 'اسم الجهاز'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'أدخل اسم الجهاز' : null),
                  TextFormField(controller: vendor,
                    decoration: const InputDecoration(labelText: 'الشركة المصنّعة'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'أدخل الشركة أو اكتب غير معروف' : null),
                  TextFormField(controller: model,
                    decoration: const InputDecoration(labelText: 'الموديل'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'أدخل الموديل أو اكتب غير معروف' : null),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: type,
                    decoration: const InputDecoration(labelText: 'نوع الجهاز'),
                    items: _types.entries.map((e) =>
                      DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
                    onChanged: (v) => setDialogState(() => type = v ?? 'unknown')),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String?>(
                    value: parent,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'الجهاز الأعلى المتصل به'),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('بدون جهاز أعلى — جذر الشبكة')),
                      ...possibleParents.map((d) => DropdownMenuItem<String?>(
                        value: d['stable_key'] as String,
                        child: Text(d['display_name'] as String? ?? d['stable_key'] as String,
                          overflow: TextOverflow.ellipsis),
                      )),
                    ],
                    onChanged: (v) => setDialogState(() => parent = v)),
                  const SizedBox(height: 10),
                  const Text('يُحفظ الربط كطوبولوجيا منطقية. لا يعني ذلك أن النظام اختبر الرابط اللاسلكي أو قاس الإشارة.',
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
                  await _repository.updateDeviceIdentity(
                    actor: widget.actor, stableKey: key,
                    displayName: name.text, vendor: vendor.text,
                    model: model.text, deviceType: type);
                  await _repository.setParent(
                    actor: widget.actor, childStableKey: key,
                    parentStableKey: parent);
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                  if (mounted) {
                    setState(_reload);
                    ScaffoldMessenger.of(this.context).showSnackBar(
                      const SnackBar(content: Text('تم حفظ بيانات الجهاز وربطه في الطوبولوجيا.')));
                  }
                } catch (error) {
                  setDialogState(() => saving = false);
                  if (dialogContext.mounted) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      SnackBar(content: Text('تعذر الحفظ: $error')));
                  }
                }
              },
              child: Text(saving ? 'جارٍ الحفظ...' : 'حفظ التعديلات')),
          ],
        ),
      ),
    );
    name.dispose();
    vendor.dispose();
    model.dispose();
  }

  Widget _discoveryCard() => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('اكتشاف الأجهزة داخل نطاق محدد',
          style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        const Text('أدخل نطاق IPv4 المحلي الذي تملكه أو تديره، مثل 192.168.1.0/24. '
          'يقتصر الفحص على /24 إلى /30 ومنافذ الإدارة المعروفة.'),
        const SizedBox(height: 8),
        TextField(
          controller: _subnetController,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            labelText: 'نطاق الشبكة CIDR',
            hintText: '192.168.1.0/24',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: _discovering ? null : _discoverSubnet,
            icon: _discovering
              ? const SizedBox(width: 16, height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.travel_explore),
            label: Text(_discovering ? 'جارٍ اكتشاف الأجهزة...' : 'ابدأ الاكتشاف'),
          ),
        ),
        const Text('الاكتشاف يثبت استجابة منفذ TCP فقط؛ ولا يستنتج الشركة أو الموديل أو MAC أو قوة الإشارة.',
          style: TextStyle(fontSize: 12)),
        if (_lastDiscoveryReport != null) ...[
          const Divider(),
          Text('نتيجة آخر اكتشاف: ${_lastDiscoveryReport!.discovered.length} جهاز مستجيب من ${_lastDiscoveryReport!.scannedAddresses} عنواناً'),
          ..._lastDiscoveryReport!.discovered.map((endpoint) => ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.router_outlined),
            title: Text(endpoint.address),
            subtitle: Text('منفذ TCP المستجيب: ${endpoint.openPorts.join(', ')} · زمن الاستجابة: ${endpoint.latencyMs.toStringAsFixed(1)} ms'),
          )),
        ],
      ]),
    ),
  );

  String _statusLabel(Object? status) {
    switch (status) {
      case 'online':
      case 'reachable': return 'يستجيب حسب آخر فحص';
      case 'offline':
      case 'unreachable': return 'لا يستجيب حسب آخر فحص';
      default: return 'غير معروف — لم يتم التحقق من الاتصال';
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(title: const Text('طوبولوجيا الشبكة'), actions: [IconButton(tooltip: 'خطوط الربط', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => NetworkLinksScreen(actor: widget.actor))), icon: const Icon(Icons.compare_arrows)), IconButton(tooltip: 'فحص الأجهزة الآن', onPressed: _monitoring ? null : () => _runMonitor(), icon: _monitoring ? const Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.monitor_heart_outlined))]),
      body: FutureBuilder<List<Map<String, Object?>>>(
        future: _devices,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) return Center(
            child: Padding(padding: const EdgeInsets.all(20),
              child: Text('تعذر تحميل أجهزة الشبكة: ${snapshot.error}')));
          final devices = snapshot.data ?? [];
          if (devices.isEmpty) return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(children: const [
              SizedBox(height: 150),
              Icon(Icons.device_hub_outlined, size: 54),
              SizedBox(height: 12),
              Center(child: Text('لا توجد أجهزة مسجلة بعد.')),
              Center(child: Text('أضف الراوتر أو نفّذ اكتشاف الشبكة أولاً.')),
              if (_canConfigure) Padding(
                padding: const EdgeInsets.all(16),
                child: _discoveryCard(),
              ),
            ]),
          );
          final byKey = {for (final d in devices) d['stable_key'] as String: d};
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                if (_canConfigure) _discoveryCard(),
                Card(child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('عدد الأجهزة المسجلة: ${devices.length}'), const SizedBox(height: 4), const Text('المراقبة تفحص منافذ الإدارة المسجلة كل 60 ثانية أثناء بقاء هذه الشاشة مفتوحة.'), if (_lastMonitorAt != null) Text('آخر فحص: ${_lastMonitorAt!.toLocal()}'), const SizedBox(height: 8), OutlinedButton.icon(onPressed: _monitoring ? null : () => _runMonitor(), icon: const Icon(Icons.radar), label: Text(_monitoring ? 'جارٍ فحص الأجهزة...' : 'فحص الأجهزة الآن'))]),
                )),
                ...devices.map((device) {
                  final key = device['stable_key'] as String;
                  final parentKey = device['parent_stable_key'] as String?;
                  final parentName = parentKey == null
                      ? 'جذر الشبكة / غير مرتبط'
                      : (byKey[parentKey]?['display_name'] as String? ?? parentKey);
                  final type = _types[device['device_type']] ?? 'غير محدد';
                  final lastSeen = device['last_seen_at'] as String?;
                  final address = device['management_address'] as String?;
                  final mac = device['mac_address'] as String?;
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          const Icon(Icons.device_hub_outlined),
                          const SizedBox(width: 8),
                          Expanded(child: Text(
                            device['display_name'] as String? ?? key,
                            style: Theme.of(context).textTheme.titleMedium)),
                          if (_canConfigure) IconButton(
                            tooltip: 'تعديل بيانات الجهاز وربطه',
                            onPressed: () => _editDevice(device, devices),
                            icon: const Icon(Icons.edit_outlined)),
                        ]),
                        Text('${device['vendor'] ?? 'شركة غير محددة'} · ${device['model'] ?? 'موديل غير محدد'}'),
                        const SizedBox(height: 4),
                        Text('النوع: $type'),
                        Text('الجهاز الأعلى: $parentName'),
                        Text('عنوان الإدارة: ${address?.isNotEmpty == true ? address : 'غير مسجل'}'),
                        if (mac?.isNotEmpty == true) Text('MAC: $mac'),
                        Text('الحالة: ${_monitorResults.containsKey(key) ? (_monitorResults[key]!.reachable ? 'يستجيب الآن' : 'لا يستجيب من هذا الهاتف') : _statusLabel(device['status'])}'),
                        if (_monitorResults[key]?.latencyMs != null) Text('زمن الاستجابة: ${_monitorResults[key]!.latencyMs} ms · المنفذ: ${_monitorResults[key]!.respondingPort}'),
                        if (_monitorResults[key]?.detail != null) Text(_monitorResults[key]!.detail!),
                        Text('آخر ظهور: ${lastSeen ?? 'لم يسجل'}'),
                        Text('طريقة التسجيل: ${device['discovery_method'] ?? 'غير محددة'}'),
                      ]),
                    ),
                  );
                }),
              ],
            ),
          );
        },
      ),
    ),
  );
}
