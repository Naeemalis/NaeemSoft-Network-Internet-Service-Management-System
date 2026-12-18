import 'package:flutter/material.dart';
import '../auth/auth_repository.dart';
import '../auth/login_screen.dart';
import '../customers/customer_sessions_screen.dart';
import '../../data/local/app_database.dart';
import '../users/user_management_screen.dart';
import '../distributors/distributor_management_screen.dart';
import '../distributors/distributor_portal_screen.dart';
import '../network/router_profiles_screen.dart';
import '../network/network_discovery_screen.dart';
import '../network/network_topology_screen.dart';

class ManagementHomeScreen extends StatelessWidget {
  const ManagementHomeScreen({super.key,required this.user});
  final AuthenticatedUser user;

  Future<void> _logout(BuildContext context) async {
    await AuthRepository().recordLogout(user);
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder:(_) => const LoginScreen()), (_) => false,
    );
  }

  Future<String> _networkName() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('network_settings',
      columns:['setting_value'],where:'setting_key = ?',whereArgs:['network_name'],limit:1);
    return rows.isEmpty ? 'شبكة غير مسماة' : rows.first['setting_value'] as String;
  }

  @override
  Widget build(BuildContext context) {
    final isManager = user.roleKey == 'system_manager';
    return Directionality(
      textDirection:TextDirection.rtl,
      child:Scaffold(
        appBar:AppBar(
          title:const Text('NaeemSoft Network'),
          actions:[IconButton(
            tooltip:'تسجيل الخروج',
            onPressed:() => _logout(context),
            icon:const Icon(Icons.logout),
          )],
        ),
        body:ListView(padding:const EdgeInsets.all(16),children:[
          FutureBuilder<String>(
            future:_networkName(),
            builder:(context,snapshot) => Card(child:ListTile(
              leading:const Icon(Icons.wifi_tethering,size:32),
              title:Text(snapshot.data ?? 'جاري تحميل اسم الشبكة...'),
              subtitle:Text('مرحباً ${user.displayName} · ${isManager ? 'مدير النظام' : user.roleKey}'),
            )),
          ),
          const SizedBox(height:12),
          if (user.can('network.sessions.view'))
            Card(child:ListTile(
              leading:const Icon(Icons.people_alt_outlined),
              title:const Text('العملاء المتصلون'),
              subtitle:const Text('مراقبة الجلسات بعد ربط مصدر المصادقة'),
              trailing:const Icon(Icons.chevron_left),
              onTap:() => Navigator.of(context).push(
                MaterialPageRoute(builder:(_) => const CustomerSessionsScreen()),
              ),
            )),
          if (isManager && user.can('network.devices.discover'))
            Card(child:ListTile(
              leading:const Icon(Icons.radar),
              title:const Text('اكتشاف أجهزة الشبكة'),
              subtitle:const Text('فحص نطاق الشبكة المحلية واكتشاف نقاط الإدارة المستجيبة'),
              trailing:const Icon(Icons.chevron_left),
              onTap:() => Navigator.of(context).push(
                MaterialPageRoute(builder:(_) => NetworkDiscoveryScreen(actor:user)),
              ),
            )),
          if (isManager && (user.can('network.devices.configure') || user.can('network.devices.view')))
            Card(child:ListTile(
              leading:const Icon(Icons.device_hub_outlined),
              title:const Text('طوبولوجيا الشبكة'),
              subtitle:const Text('عرض الأجهزة وربط الراوتر والجسور ونقاط الوصول والأجهزة التابعة'),
              trailing:const Icon(Icons.chevron_left),
              onTap:() => Navigator.of(context).push(
                MaterialPageRoute(builder:(_) => NetworkTopologyScreen(actor:user)),
              ),
            )),
          if (isManager && (user.can('network.devices.configure') || user.can('network.devices.view')))
            Card(child:ListTile(
              leading:const Icon(Icons.router_outlined),
              title:const Text('إعداد الراوتر وخادم المصادقة'),
              subtitle:const Text('إدخال الشركة والموديل وعنوان الإدارة وبيانات الاتصال'),
              trailing:const Icon(Icons.chevron_left),
              onTap:() => Navigator.of(context).push(
                MaterialPageRoute(builder:(_) => RouterProfilesScreen(actor:user)),
              ),
            )),
          if (user.roleKey == 'distributor' && user.can('distributors.requests.create'))
            Card(child:ListTile(
              leading:const Icon(Icons.confirmation_number_outlined),
              title:const Text('بوابة موزع الكروت'),
              subtitle:const Text('عرض الباقات المخصصة وإرسال طلبات الكروت'),
              trailing:const Icon(Icons.chevron_left),
              onTap:() => Navigator.of(context).push(
                MaterialPageRoute(builder:(_) => DistributorPortalScreen(actor:user)),
              ),
            )),
          if (isManager && user.can('distributors.manage'))
            Card(child:ListTile(
              leading:const Icon(Icons.storefront_outlined),
              title:const Text('إدارة الموزعين والكروت'),
              subtitle:const Text('اعتماد الموزعين ومراجعة طلبات الكروت'),
              trailing:const Icon(Icons.chevron_left),
              onTap:() => Navigator.of(context).push(
                MaterialPageRoute(builder:(_) => DistributorManagementScreen(actor:user)),
              ),
            )),
          if (isManager && user.can('users.manage'))
            Card(child:ListTile(
              leading:const Icon(Icons.admin_panel_settings_outlined),
              title:const Text('إدارة المستخدمين والصلاحيات'),
              subtitle:const Text('إنشاء الحسابات وتحديد الصلاحيات وإيقافها'),
              trailing:const Icon(Icons.chevron_left),
              onTap:() => Navigator.of(context).push(
                MaterialPageRoute(builder:(_) => UserManagementScreen(actor:user)),
              ),
            )),
          const Card(child:ListTile(
            leading:Icon(Icons.info_outline),
            title:Text('حالة الربط'),
            subtitle:Text('لم يتم ربط راوتر أو خادم مصادقة بعد. لن تُعرض جلسات وهمية.'),
          )),
        ]),
      ),
    );
  }
}
