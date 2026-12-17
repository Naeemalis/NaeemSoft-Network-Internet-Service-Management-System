import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../auth/auth_repository.dart';
import 'distributor_management_repository.dart';

class VoucherInventoryScreen extends StatefulWidget {
  const VoucherInventoryScreen({super.key, required this.actor});
  final AuthenticatedUser actor;

  @override
  State<VoucherInventoryScreen> createState() => _VoucherInventoryScreenState();
}

class _VoucherInventoryScreenState extends State<VoucherInventoryScreen> {
  final _repository = DistributorManagementRepository();
  late Future<List<Map<String, Object?>>> _cards;
  String? _filter;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _cards = _repository.listVoucherCredentials(widget.actor, status: _filter);
  }

  String _statusLabel(Object? status) => switch (status) {
    'assigned' => 'في مخزون الموزع',
    'sold' => 'مباع',
    'active' => 'مفعّل',
    'expired' => 'منتهي',
    'suspended' => 'موقوف',
    _ => status?.toString() ?? 'غير معروف',
  };

  Future<void> _showCredentials(Map<String, Object?> card) async {
    try {
      final password = await _repository.revealVoucherPassword(
        widget.actor, card['id'] as int);
      if (!mounted) return;
      final snapshot = jsonDecode(card['package_snapshot_json'] as String)
          as Map<String, dynamic>;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('بيانات كرت الإنترنت'),
          content: SizedBox(width: 360, child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('الباقة: ${snapshot['package_name'] ?? card['package_name']}'),
              const SizedBox(height: 12),
              SelectableText('اسم المستخدم: ${card['username']}'),
              const SizedBox(height: 8),
              SelectableText('كلمة المرور: $password'),
              const SizedBox(height: 8),
              Text('الحجم: ${snapshot['data_mb']} MB'),
              Text('وقت الاستخدام: ${snapshot['duration_minutes']} دقيقة'),
              Text('الصلاحية: ${snapshot['validity_days']} يوم'),
            ],
          )),
          actions: [
            TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(
                  text: 'Username: ${card['username']}\nPassword: $password'));
                if (dialogContext.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تم نسخ بيانات الدخول.')));
                }
              },
              icon: const Icon(Icons.copy), label: const Text('نسخ بيانات الدخول')),
            TextButton(onPressed: () => Navigator.pop(dialogContext),
              child: const Text('إغلاق')),
          ],
        ),
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())));
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(title: const Text('هويات كروت الإنترنت')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: DropdownButtonFormField<String?>(
            value: _filter,
            decoration: const InputDecoration(
              labelText: 'تصفية حسب حالة الكرت',
              border: OutlineInputBorder()),
            items: const [
              DropdownMenuItem<String?>(value: null, child: Text('كل الكروت')),
              DropdownMenuItem<String?>(value: 'assigned', child: Text('في المخزون')),
              DropdownMenuItem<String?>(value: 'sold', child: Text('مباع')),
              DropdownMenuItem<String?>(value: 'active', child: Text('مفعّل')),
              DropdownMenuItem<String?>(value: 'expired', child: Text('منتهي')),
              DropdownMenuItem<String?>(value: 'suspended', child: Text('موقوف')),
            ],
            onChanged: (value) => setState(() {
              _filter = value;
              _reload();
            }),
          ),
        ),
        Expanded(child: FutureBuilder<List<Map<String, Object?>>>(
          future: _cards,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) return Center(
              child: Padding(padding: const EdgeInsets.all(16),
                child: Text(snapshot.error.toString())));
            final cards = snapshot.data ?? [];
            if (cards.isEmpty) return const Center(
              child: Text('لا توجد كروت مطابقة لهذا الاختيار.'));
            return RefreshIndicator(
              onRefresh: () async => setState(_reload),
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                itemCount: cards.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (context, index) {
                  final card = cards[index];
                  return Card(child: ListTile(
                    leading: const Icon(Icons.confirmation_number_outlined),
                    title: Text(card['username'] as String),
                    subtitle: Text(
                      '${card['package_name']} · ${_statusLabel(card['status'])}'
                      '${widget.actor.roleKey == 'system_manager' ? ' · ${card['business_name']}' : ''}'),
                    trailing: IconButton(
                      tooltip: 'عرض بيانات الدخول',
                      icon: const Icon(Icons.visibility_outlined),
                      onPressed: () => _showCredentials(card),
                    ),
                    onTap: () => _showCredentials(card),
                  ));
                },
              ),
            );
          },
        )),
      ]),
    ),
  );
}
