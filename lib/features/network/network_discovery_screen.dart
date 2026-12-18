import 'package:flutter/material.dart';

import '../auth/auth_repository.dart';
import 'network_discovery_service.dart';

class NetworkDiscoveryScreen extends StatefulWidget {
  const NetworkDiscoveryScreen({super.key, required this.actor});
  final AuthenticatedUser actor;

  @override
  State<NetworkDiscoveryScreen> createState() => _NetworkDiscoveryScreenState();
}

class _NetworkDiscoveryScreenState extends State<NetworkDiscoveryScreen> {
  final _range = TextEditingController(text: '192.168.1.0/24');
  final _service = NetworkDiscoveryService();
  bool _scanning = false;
  String? _error;
  List<DiscoveredEndpoint> _results = [];

  Future<void> _scan() async {
    setState(() {
      _scanning = true;
      _error = null;
      _results = [];
    });
    try {
      final found = await _service.discoverPrivateIpv4Cidr(
        actor: widget.actor,
        cidr: _range.text,
      );
      if (!mounted) return;
      setState(() => _results = found);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  @override
  void dispose() {
    _range.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(title: const Text('اكتشاف أجهزة الشبكة')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'أدخل نطاق الشبكة المحلية التي تملكها أو تديرها. سيجري فحص منافذ الإدارة الشائعة فقط، ولن تُرسل أي بيانات دخول أو تغييرات إلى الأجهزة.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _range,
            decoration: const InputDecoration(
              labelText: 'نطاق IPv4 بصيغة CIDR',
              hintText: '192.168.1.0/24',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _scanning ? null : _scan,
            icon: _scanning
                ? const SizedBox(width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.radar),
            label: Text(_scanning ? 'جارٍ الفحص...' : 'بدء الاكتشاف'),
          ),
          const SizedBox(height: 12),
          const Text(
            'تنبيه: ظهور منفذ مفتوح يعني وجود نقطة اتصال فقط، ولا يثبت نوع الجهاز أو الشركة أو أنه راوتر. يجب على المدير مراجعة كل نتيجة وربطها يدويًا بالطوبولوجيا.',
            style: TextStyle(fontSize: 12),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),
          if (!_scanning && _error == null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text('عدد نقاط الإدارة المكتشفة: ${_results.length}',
                  style: Theme.of(context).textTheme.titleMedium),
            ),
          ..._results.map((endpoint) => Card(
            child: ListTile(
              leading: const Icon(Icons.devices_other),
              title: Text(endpoint.address),
              subtitle: Text('منافذ مفتوحة: ${endpoint.openPorts.join(', ')}\nالحالة: نقطة اتصال مستجيبة — النوع غير محدد'),
              isThreeLine: true,
            ),
          )),
        ],
      ),
    ),
  );
}
