import 'package:flutter/material.dart';
import '../auth/auth_repository.dart';
import 'network_link_probe.dart';
import 'network_link_repository.dart';
import 'network_link_monitor.dart';
import 'tcp_network_link_probe.dart';
import 'snmp_v2c_network_link_probe.dart';
import 'snmp_community_vault.dart';
import 'snmp_v2c_device_writer.dart';
import 'network_topology_repository.dart';

class NetworkLinksScreen extends StatefulWidget {
  const NetworkLinksScreen({super.key, required this.actor});
  final AuthenticatedUser actor;
  @override
  State<NetworkLinksScreen> createState() => _NetworkLinksScreenState();
}

class _NetworkLinksScreenState extends State<NetworkLinksScreen> {
  final _links = NetworkLinkRepository();
  final _devices = NetworkTopologyRepository();
  late Future<List<NetworkLink>> _linkFuture;
  late Future<List<Map<String, Object?>>> _deviceFuture;
  bool _saving = false;
  bool _monitoring = false;
  final _snmpCommunity = TextEditingController();
  final _snmpWriteCommunity = TextEditingController();
  final _snmpVault = const SnmpCommunityVault();

  bool get _canConfigure => widget.actor.roleKey == 'system_manager' &&
      widget.actor.can('network.devices.configure');

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _snmpCommunity.dispose();
    _snmpWriteCommunity.dispose();
    super.dispose();
  }

  void _reload() {
    _linkFuture = _links.listLinks(widget.actor);
    _deviceFuture = _devices.listDevices(widget.actor);
  }

  Future<void> _inspectLinks() async {
    if (_monitoring) return;
    setState(() => _monitoring = true);
    try {
      final monitor = NetworkLinkMonitor(
        repository: _links,
        registry: NetworkLinkProbeRegistry(
          probes: [const TcpManagementLinkProbe(), SnmpV2cNetworkLinkProbe(vault: _snmpVault)],
        ),
      );
      final report = await monitor.inspectAll(widget.actor);
      if (!mounted) return;
      setState(_reload);
      final message = 'تم فحص ${report.checked.length} خط، والموصلات غير المتاحة: ${report.unsupported.length}.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('تعذر فحص خطوط الربط: $error')));
    } finally {
      if (mounted) setState(() => _monitoring = false);
    }
  }

  Future<void> _runSnmpWrite(NetworkLink link, String action) async {
    if (!_canConfigure || !widget.actor.can('network.devices.control')) return;
    final address = link.managementAddress?.trim() ?? '';
    if (address.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل عنوان إدارة الجهاز أولاً.')));
      return;
    }
    final writer = SnmpV2cDeviceWriter(vault: _snmpVault);
    try {
      SnmpWriteResult result;
      if (action == 'location' || action == 'contact') {
        final value = TextEditingController();
        final label = action == 'location' ? 'موقع الجهاز' : 'جهة الاتصال';
        final accepted = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text('تعديل $label'),
            content: TextField(controller: value, maxLength: 255,
              decoration: InputDecoration(labelText: label)),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('إلغاء')),
              FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('تنفيذ')),
            ],
          ),
        );
        if (accepted != true || !mounted) { value.dispose(); return; }
        result = action == 'location'
          ? await writer.setSystemLocation(actor: widget.actor,
              deviceStableKey: link.targetDeviceKey, managementAddress: address,
              location: value.text)
          : await writer.setSystemContact(actor: widget.actor,
              deviceStableKey: link.targetDeviceKey, managementAddress: address,
              contact: value.text);
        value.dispose();
      } else {
        final index = int.tryParse(link.interfaceName?.trim() ?? '');
        if (index == null || index < 1) {
          throw StateError('يجب تحديد IF-MIB interface index لهذا الخط أولاً.');
        }
        if (action == 'disable') {
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: const Text('تأكيد تعطيل الواجهة'),
              content: const Text('قد يؤدي تعطيل هذه الواجهة إلى قطع الاتصال بالجهاز أو بالشبكة التابعة له. هل تريد المتابعة؟'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('إلغاء')),
                FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('تعطيل الواجهة')),
              ],
            ),
          );
          if (confirmed != true || !mounted) return;
        }
        result = await writer.setInterfaceEnabled(
          actor: widget.actor, deviceStableKey: link.targetDeviceKey,
          managementAddress: address, interfaceIndex: index,
          enabled: action == 'enable',
        );
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم إرسال أمر: ${result.description}')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('لم يتم تأكيد تنفيذ الأمر: $error')));
    }
  }

  Future<void> _addLink(List<Map<String, Object?>> devices) async {
    if (!_canConfigure || devices.length < 2) return;
    final key = TextEditingController();
    final address = TextEditingController();
    final iface = TextEditingController();
    final writeCommunity = TextEditingController();
    final form = GlobalKey<FormState>();
    String? source = devices.first['stable_key'] as String;
    String? target = devices.firstWhere(
      (d) => d['stable_key'] != source)['stable_key'] as String;
    var type = 'wireless_backhaul';
    var protocol = 'tcp';
    final types = <String, String>{
      'wireless_backhaul': 'ربط لاسلكي Backhaul',
      'wireless_bridge': 'جسر لاسلكي',
      'ethernet': 'كابل Ethernet',
      'fiber': 'ألياف ضوئية',
      'point_to_multipoint': 'نقطة إلى عدة نقاط',
      'other': 'أخرى',
    };
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: const Text('إضافة خط ربط'),
          content: SizedBox(
            width: 480,
            child: Form(
              key: form,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextFormField(controller: key,
                    decoration: const InputDecoration(labelText: 'معرّف خط الربط'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'أدخل معرفاً ثابتاً' : null),
                  DropdownButtonFormField<String>(
                    value: source, isExpanded: true,
                    decoration: const InputDecoration(labelText: 'الجهاز المرسل / المصدر'),
                    items: devices.map((d) => DropdownMenuItem(
                      value: d['stable_key'] as String,
                      child: Text(d['display_name'] as String? ?? d['stable_key'] as String,
                        overflow: TextOverflow.ellipsis))).toList(),
                    onChanged: (v) => setDialog(() {
                      source = v;
                      if (source == target) {
                        target = devices.firstWhere((d) => d['stable_key'] != source)['stable_key'] as String;
                      }
                    })),
                  DropdownButtonFormField<String>(
                    value: target, isExpanded: true,
                    decoration: const InputDecoration(labelText: 'الجهاز المستقبل / الوجهة'),
                    items: devices.where((d) => d['stable_key'] != source).map((d) =>
                      DropdownMenuItem(value: d['stable_key'] as String,
                        child: Text(d['display_name'] as String? ?? d['stable_key'] as String,
                          overflow: TextOverflow.ellipsis))).toList(),
                    onChanged: (v) => setDialog(() => target = v)),
                  DropdownButtonFormField<String>(
                    value: type,
                    decoration: const InputDecoration(labelText: 'نوع خط الربط'),
                    items: types.entries.map((e) => DropdownMenuItem(
                      value: e.key, child: Text(e.value))).toList(),
                    onChanged: (v) => setDialog(() => type = v ?? 'other')),
                  DropdownButtonFormField<String>(
                    value: protocol,
                    decoration: const InputDecoration(labelText: 'بروتوكول المجس المطلوب'),
                    items: const [
                      DropdownMenuItem(value: 'snmp', child: Text('SNMP')),
                      DropdownMenuItem(value: 'api', child: Text('Vendor API')),
                      DropdownMenuItem(value: 'tcp', child: Text('TCP reachability')),
                    ],
                    onChanged: (v) => setDialog(() => protocol = v ?? 'snmp')),
                  TextFormField(controller: address,
                    decoration: const InputDecoration(labelText: 'عنوان إدارة جهاز/واجهة الربط (اختياري)')),
                  TextFormField(controller: iface,
                    decoration: const InputDecoration(
                      labelText: 'رقم الواجهة IF-MIB index (مطلوب لعدادات SNMP)',
                      hintText: 'مثال: 2',
                    ),
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      if (protocol == 'snmp' && (int.tryParse((v ?? '').trim()) ?? 0) < 1) {
                        return 'أدخل رقم واجهة SNMP صحيحاً مثل 2';
                      }
                      return null;
                    }),
                  if (protocol == 'snmp') TextFormField(
                    controller: _snmpCommunity,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'SNMP v2c community (سرّ القراءة)'),
                    validator: (v) => protocol == 'snmp' && (v == null || v.isEmpty)
                        ? 'أدخل SNMP community' : null,
                  ),
                  if (protocol == 'snmp') TextFormField(
                    controller: writeCommunity,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'SNMP v2c write community (اختياري)'),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'SNMP v2c للقراءة فقط، لكنه يرسل community دون تشفير. استخدمه على شبكة إدارة موثوقة مع ACL، وفضّل SNMPv3 authPriv عند توفره. لا تستخدم community عامة مثل public.',
                    style: TextStyle(fontSize: 12),
                  ),
                ]),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: _saving ? null : () => Navigator.pop(dialogContext),
              child: const Text('إلغاء')),
            FilledButton(
              onPressed: _saving ? null : () async {
                if (!form.currentState!.validate() || source == null ||
                    target == null || source == target) return;
                setDialog(() => _saving = true);
                try {
                  var snmpSecretSaved = false;
                  try {
                    if (protocol == 'snmp') {
                      await _snmpVault.write(linkStableKey: key.text.trim(),
                          community: _snmpCommunity.text);
                      snmpSecretSaved = true;
                      if (writeCommunity.text.isNotEmpty) {
                        await _snmpVault.writeWriteCommunity(
                          deviceStableKey: target!, community: writeCommunity.text);
                      }
                    }
                    await _links.saveLink(actor: widget.actor, link: NetworkLink(
                      stableKey: key.text.trim(), sourceDeviceKey: source!,
                      targetDeviceKey: target!, linkType: type, probeProtocol: protocol,
                      managementAddress: address.text.trim().isEmpty ? null : address.text.trim(),
                      interfaceName: iface.text.trim().isEmpty ? null : iface.text.trim(),
                    ));
                  } catch (_) {
                    if (snmpSecretSaved) await _snmpVault.delete(key.text.trim());
                    rethrow;
                  }
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                  if (mounted) setState(_reload);
                } catch (error) {
                  setDialog(() => _saving = false);
                  if (dialogContext.mounted) ScaffoldMessenger.of(dialogContext)
                    .showSnackBar(SnackBar(content: Text('تعذر حفظ خط الربط: $error')));
                }
              },
              child: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ خط الربط')),
          ],
        ),
      ),
    );
    key.dispose();
    address.dispose();
    iface.dispose();
    writeCommunity.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(title: const Text('خطوط ربط الشبكة')),
      body: FutureBuilder<List<Map<String, Object?>>>(
        future: _deviceFuture,
        builder: (context, deviceSnapshot) {
          if (!deviceSnapshot.hasData) {
            if (deviceSnapshot.hasError) return Center(child: Text('تعذر تحميل الأجهزة: ${deviceSnapshot.error}'));
            return const Center(child: CircularProgressIndicator());
          }
          final devices = deviceSnapshot.data!;
          return FutureBuilder<List<NetworkLink>>(
            future: _linkFuture,
            builder: (context, linkSnapshot) {
              if (linkSnapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (linkSnapshot.hasError) return Center(child: Text('تعذر تحميل خطوط الربط: ${linkSnapshot.error}'));
              final links = linkSnapshot.data ?? [];
              return RefreshIndicator(
                onRefresh: () async => setState(_reload),
                child: ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    Card(child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('خطوط الربط المسجلة: ${links.length}'),
                        const Text('كل خط يربط جهاز مصدر بجهاز وجهة، وتُحفظ قراءاته التاريخية بصورة مستقلة.'),
                        Align(
                          alignment: Alignment.centerRight,
                          child: OutlinedButton.icon(
                            onPressed: _monitoring ? null : _inspectLinks,
                            icon: _monitoring
                                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                : const Icon(Icons.radar),
                            label: Text(_monitoring ? 'جارٍ فحص خطوط الربط...' : 'فحص خطوط الربط الآن'),
                          ),
                        ),
                        if (_canConfigure) Align(
                          alignment: Alignment.centerLeft,
                          child: FilledButton.icon(
                            onPressed: devices.length < 2 ? null : () => _addLink(devices),
                            icon: const Icon(Icons.add_link), label: const Text('إضافة خط ربط')),
                        ),
                      ]),
                    )),
                    if (devices.length < 2)
                      const Card(child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('سجّل جهازين على الأقل قبل إضافة خط ربط بينهما.'))),
                    ...links.map((link) {
                      final from = devices.where((d) => d['stable_key'] == link.sourceDeviceKey);
                      final to = devices.where((d) => d['stable_key'] == link.targetDeviceKey);
                      final fromName = from.isEmpty ? link.sourceDeviceKey :
                        (from.first['display_name'] as String? ?? link.sourceDeviceKey);
                      final toName = to.isEmpty ? link.targetDeviceKey :
                        (to.first['display_name'] as String? ?? link.targetDeviceKey);
                      return Card(child: ListTile(
                        leading: const Icon(Icons.compare_arrows),
                        title: Text('$fromName ← $toName'),
                        subtitle: Text('النوع: ${link.linkType} · المجس: ${link.probeProtocol}\nالحالة: ${link.status == 'reachable' ? 'يمكن الوصول' : link.status == 'unreachable' ? 'لا يستجيب' : 'لم يُفحص'}\nآخر فحص: ${link.lastProbeAt ?? 'لا يوجد'}\nالعنوان: ${link.managementAddress ?? 'غير محدد'}'),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(link.status == 'reachable' ? Icons.check_circle_outline : link.status == 'unreachable' ? Icons.error_outline : Icons.help_outline),
                          if (_canConfigure && widget.actor.can('network.devices.control') && link.probeProtocol == 'snmp')
                            PopupMenuButton<String>(
                              tooltip: 'أوامر الكتابة إلى الجهاز',
                              onSelected: (action) => _runSnmpWrite(link, action),
                              itemBuilder: (context) => const [
                                PopupMenuItem(value: 'location', child: Text('تعديل موقع الجهاز')),
                                PopupMenuItem(value: 'contact', child: Text('تعديل جهة الاتصال')),
                                PopupMenuDivider(),
                                PopupMenuItem(value: 'enable', child: Text('تفعيل الواجهة')),
                                PopupMenuItem(value: 'disable', child: Text('تعطيل الواجهة')),
                              ],
                            ),
                        ]),
                      ));
                    }),
                    if (links.isEmpty)
                      const Padding(padding: EdgeInsets.all(20),
                        child: Center(child: Text('لم تُسجل خطوط ربط بعد.'))),
                  ],
                ),
              );
            },
          );
        },
      ),
    ),
  );
}
