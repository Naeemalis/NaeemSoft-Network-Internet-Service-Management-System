import 'package:flutter/material.dart';
import '../../data/local/app_database.dart';
import 'auth_repository.dart';
import 'login_screen.dart';

class InstallationSetupScreen extends StatefulWidget {
  const InstallationSetupScreen({super.key});
  @override
  State<InstallationSetupScreen> createState() => _InstallationSetupScreenState();
}

class _InstallationSetupScreenState extends State<InstallationSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _networkName = TextEditingController();
  final _ownerName = TextEditingController();
  final _country = TextEditingController();
  final _city = TextEditingController();
  final _currency = TextEditingController();
  final _username = TextEditingController();
  final _displayName = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  bool _busy = false;
  bool _obscure = true;

  @override
  void dispose() {
    for (final c in [_networkName,_ownerName,_country,_city,_currency,_username,_displayName,_password,_confirmPassword]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'هذا الحقل مطلوب' : null;

  Future<void> _save() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final auth = AuthRepository();
      if (await auth.hasAnyUser()) throw StateError('النظام مهيأ مسبقاً ويوجد حساب مدير.');
      await auth.createInitialManager(
        username:_username.text, displayName:_displayName.text, password:_password.text,
      );
      final db = await AppDatabase.instance.database;
      final now = DateTime.now().toUtc().toIso8601String();
      final values = <String,String>{
        'network_name':_networkName.text.trim(),
        'owner_name':_ownerName.text.trim(),
        'country':_country.text.trim(),
        'city':_city.text.trim(),
        'currency':_currency.text.trim().toUpperCase(),
      };
      await db.transaction((txn) async {
        final batch = txn.batch();
        for (final entry in values.entries) {
          batch.insert('network_settings', {
            'setting_key':entry.key, 'setting_value':entry.value, 'updated_at':now,
          });
        }
        await batch.commit(noResult:true);
        await txn.insert('audit_log', {
          'action_key':'installation.initialized',
          'target_type':'installation',
          'target_id':'local',
          'details_json':'{"source":"first_run_setup"}',
          'occurred_at':now,
        });
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content:Text('تم إنشاء حساب مدير النظام وحفظ بيانات الشبكة على هذا الجهاز.')),
      );
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder:(_) => const LoginScreen()), (_) => false,
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content:Text('تعذر إكمال الإعداد: $error')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection:TextDirection.rtl,
      child:Scaffold(
        appBar:AppBar(title:const Text('الإعداد الأولي للشبكة')),
        body:SafeArea(child:Form(
          key:_formKey,
          child:ListView(padding:const EdgeInsets.all(20),children:[
            const Icon(Icons.settings_suggest_outlined,size:48),
            const SizedBox(height:8),
            Text('بيانات الشبكة',style:Theme.of(context).textTheme.titleLarge),
            const SizedBox(height:12),
            _field(_networkName,'اسم الشبكة'),
            _field(_ownerName,'اسم المالك'),
            _field(_country,'الدولة'),
            _field(_city,'المدينة'),
            _field(_currency,'رمز العملة (مثال: DJF أو USD)'),
            const Divider(height:32),
            Text('حساب مدير النظام',style:Theme.of(context).textTheme.titleLarge),
            const SizedBox(height:12),
            _field(_displayName,'اسم المدير الظاهر'),
            _field(_username,'اسم المستخدم'),
            TextFormField(
              controller:_password, obscureText:_obscure,
              validator:(v) => v == null || v.length < 12 ? 'استخدم كلمة مرور من 12 حرفاً على الأقل' : null,
              decoration:InputDecoration(
                labelText:'كلمة المرور (12 حرفاً على الأقل)',
                border:const OutlineInputBorder(),
                suffixIcon:IconButton(
                  onPressed:() => setState(() => _obscure = !_obscure),
                  icon:Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                ),
              ),
            ),
            const SizedBox(height:12),
            TextFormField(
              controller:_confirmPassword, obscureText:true,
              validator:(v) => v != _password.text ? 'كلمتا المرور غير متطابقتين' : null,
              decoration:const InputDecoration(labelText:'تأكيد كلمة المرور',border:OutlineInputBorder()),
            ),
            const SizedBox(height:24),
            FilledButton(
              onPressed:_busy ? null : _save,
              child:_busy ? const CircularProgressIndicator() : const Text('حفظ الإعداد وإنشاء المدير'),
            ),
            const SizedBox(height:12),
            const Text(
              'تُحفظ البيانات محلياً على جهاز خادم الشبكة. لا توجد مطالبة بترخيص أو اشتراك لتشغيل التطبيق.',
              textAlign:TextAlign.center,
            ),
          ]),
        )),
      ),
    );
  }

  Widget _field(TextEditingController controller,String label) => Padding(
    padding:const EdgeInsets.only(bottom:12),
    child:TextFormField(
      controller:controller, validator:_required,
      decoration:InputDecoration(labelText:label,border:const OutlineInputBorder()),
    ),
  );
}
