import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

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
  final Set<int> _selectedIds = <int>{};
  String _filter = 'all';
  bool _printing = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _cards = _repository.listVoucherCredentials(
      widget.actor, status: _filter == 'all' ? null : _filter);
  }

  String _statusLabel(Object? status) => switch (status) {
    'assigned' => 'في مخزون الموزع',
    'sold' => 'مباع',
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

  Future<pw.Font> _loadArabicFont() async {
    const candidates = [
      '/system/fonts/NotoNaskhArabicUI-Regular.ttf',
      '/system/fonts/NotoNaskhArabic-Regular.ttf',
      '/system/fonts/NotoSansArabicUI-Regular.ttf',
    ];
    for (final path in candidates) {
      final file = File(path);
      if (await file.exists()) {
        return pw.Font.ttf(ByteData.sublistView(await file.readAsBytes()));
      }
    }
    throw StateError(
      'لم نعثر على خط عربي في نظام Android؛ تعذرت طباعة أسماء الشبكة والباقات العربية بشكل صحيح.');
  }

  Future<void> _printSelected(List<Map<String, Object?>> visibleCards) async {
    if (_printing) return;
    final selected = visibleCards.where((card) =>
      _selectedIds.contains(card['id']) && card['status'] == 'assigned').toList();
    if (selected.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('حدد كرتاً واحداً على الأقل من الكروت الموجودة في المخزون.')));
      return;
    }
    setState(() => _printing = true);
    try {
      final networkName = await _repository.getNetworkDisplayName();
      final arabicFont = await _loadArabicFont();
      final printCards = <Map<String, String>>[];
      for (final card in selected) {
        final snapshot = jsonDecode(card['package_snapshot_json'] as String)
            as Map<String, dynamic>;
        final password = await _repository.revealVoucherPassword(
          widget.actor, card['id'] as int);
        printCards.add({
          'network': networkName,
          'package': (snapshot['package_name'] ?? card['package_name']).toString(),
          'username': card['username'].toString(),
          'password': password,
          'data': snapshot['data_mb'].toString(),
          'duration': snapshot['duration_minutes'].toString(),
          'validity': snapshot['validity_days'].toString(),
          'price': '${snapshot['price_minor']} ${snapshot['currency_code']}',
        });
      }
      final document = pw.Document();
      pw.Widget cardWidget(Map<String, String> card) => pw.Container(
        height: 142,
        margin: const pw.EdgeInsets.all(5),
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey700, width: 0.8),
          borderRadius: pw.BorderRadius.circular(5),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(card['network']!, maxLines: 1,
              textDirection: pw.TextDirection.rtl,
              style: pw.TextStyle(font: arabicFont, fontSize: 12, fontWeight: pw.FontWeight.bold)),
            pw.Text(card['package']!, maxLines: 1,
              textDirection: pw.TextDirection.rtl,
              style: pw.TextStyle(font: arabicFont, fontSize: 10, fontWeight: pw.FontWeight.bold)),
            pw.Text('اسم المستخدم: ${card['username']}',
              textDirection: pw.TextDirection.rtl,
              style: pw.TextStyle(font: arabicFont, fontSize: 9)),
            pw.Text('كلمة المرور: ${card['password']}',
              textDirection: pw.TextDirection.rtl,
              style: pw.TextStyle(font: arabicFont, fontSize: 9)),
            pw.Text('البيانات: ${card['data']} MB   الوقت: ${card['duration']} دقيقة',
              textDirection: pw.TextDirection.rtl,
              style: pw.TextStyle(font: arabicFont, fontSize: 8)),
            pw.Text('الصلاحية: ${card['validity']} يوم   السعر: ${card['price']}',
              textDirection: pw.TextDirection.rtl,
              style: pw.TextStyle(font: arabicFont, fontSize: 8)),
          ],
        ),
      );
      for (var start = 0; start < printCards.length; start += 10) {
        final pageCards = printCards.skip(start).take(10).toList();
        document.addPage(pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(20),
          build: (_) => pw.Column(children: [
            pw.Expanded(child: pw.Table(
              columnWidths: {
                0: const pw.FlexColumnWidth(),
                1: const pw.FlexColumnWidth(),
              },
              children: List.generate((pageCards.length + 1) ~/ 2, (row) {
                final left = pageCards[row * 2];
                final rightIndex = row * 2 + 1;
                return pw.TableRow(children: [
                  cardWidget(left),
                  rightIndex < pageCards.length
                    ? cardWidget(pageCards[rightIndex])
                    : pw.SizedBox(height: 142),
                ]);
              }),
            )),
            pw.Align(alignment: pw.Alignment.centerRight,
              child: pw.Text('Keep this card private. One card per customer.',
                style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700))),
          ]),
        ));
      }
      await Printing.layoutPdf(
        name: 'naeemsoft-vouchers.pdf',
        onLayout: (_) async => document.save(),
      );
      if (mounted) setState(() => _selectedIds.clear());
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذرت الطباعة: $error')));
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(title: const Text('هويات كروت الإنترنت')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: DropdownButtonFormField<String>(
            value: _filter,
            decoration: const InputDecoration(
              labelText: 'تصفية حسب حالة الكرت',
              border: OutlineInputBorder()),
            items: const [
              DropdownMenuItem<String>(value: 'all', child: Text('كل الكروت')),
              DropdownMenuItem<String>(value: 'assigned', child: Text('في المخزون')),
              DropdownMenuItem<String>(value: 'sold', child: Text('مباع')),
            ],
            onChanged: (value) => setState(() {
              _filter = value ?? 'all';
              _selectedIds.clear();
              _reload();
            }),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(children: [
            Expanded(child: Text('المحدد للطباعة: ${_selectedIds.length}')),
            TextButton(
              onPressed: () => setState(() => _selectedIds.clear()),
              child: const Text('إلغاء التحديد')),
          ]),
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
              onRefresh: () async => setState(() {
                _selectedIds.clear();
                _reload();
              }),
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                itemCount: cards.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (context, index) {
                  final card = cards[index];
                  final id = card['id'] as int;
                  final printable = card['status'] == 'assigned';
                  return Card(child: ListTile(
                    leading: printable ? Checkbox(
                      value: _selectedIds.contains(id),
                      onChanged: (value) => setState(() {
                        if (value == true) { _selectedIds.add(id); }
                        else { _selectedIds.remove(id); }
                      }),
                    ) : const Icon(Icons.lock_outline),
                    title: Text(card['username'] as String),
                    subtitle: Text(
                      '${card['package_name']} · ${_statusLabel(card['status'])}'
                      '${widget.actor.roleKey == 'system_manager' ? ' · ${card['business_name']}' : ''}'),
                    trailing: IconButton(
                      tooltip: 'عرض بيانات الدخول',
                      icon: const Icon(Icons.visibility_outlined),
                      onPressed: () => _showCredentials(card),
                    ),
                    onTap: printable ? () => setState(() {
                      if (!_selectedIds.add(id)) _selectedIds.remove(id);
                    }) : () => _showCredentials(card),
                  ));
                },
              ),
            );
          },
        )),
        SafeArea(top: false, child: Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: _printing ? null : () => _cards.then(
              (cards) => _printSelected(cards)),
            icon: _printing
              ? const SizedBox(width: 18, height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.print),
            label: Text(_printing ? 'جارٍ تجهيز ملف الطباعة...' : 'طباعة الكروت المحددة PDF'),
          )),
        )),
      ]),
    ),
  );
}
