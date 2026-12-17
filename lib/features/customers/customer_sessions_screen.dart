import 'package:flutter/material.dart';

class CustomerSessionsScreen extends StatelessWidget {
  const CustomerSessionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('العملاء المتصلون')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: const [
            Card(
              child: ListTile(
                leading: Icon(Icons.info_outline),
                title: Text('لا يوجد مصدر بيانات متصل حالياً'),
                subtitle: Text(
                  'ستظهر الجلسات الحية بعد ربط الراوتر أو خادم المصادقة '
                  'وتأكيد الاتصال به.',
                ),
              ),
            ),
            SizedBox(height: 12),
            Text('البيانات التي ستعرض لكل جلسة:'),
            ListTile(
              leading: Icon(Icons.person_outline),
              title: Text('المشترك والكرت وطريقة المصادقة'),
            ),
            ListTile(
              leading: Icon(Icons.router_outlined),
              title: Text('الراوتر والهوائي ونقطة الوصول'),
            ),
            ListTile(
              leading: Icon(Icons.data_usage),
              title: Text('الاستهلاك والسرعة والوقت المتبقي'),
            ),
            ListTile(
              leading: Icon(Icons.power_settings_new),
              title: Text('حالة الاتصال وإجراء الفصل المصرح به'),
            ),
          ],
        ),
      ),
    );
  }
}
