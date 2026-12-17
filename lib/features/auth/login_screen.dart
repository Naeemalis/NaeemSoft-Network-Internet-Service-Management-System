import 'package:flutter/material.dart';
import 'auth_repository.dart';
import '../home/management_home_screen.dart';
import 'installation_setup_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _auth = AuthRepository();
  bool _busy = false;
  bool _obscure = true;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final user = await _auth.signIn(
        username:_usernameController.text,password:_passwordController.text,
      );
      if (!mounted) return;
      if (user == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content:Text('اسم المستخدم أو كلمة المرور غير صحيحة، أو الحساب موقوف.')),
        );
        return;
      }
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder:(_) => ManagementHomeScreen(user:user)),
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content:Text('تعذر تسجيل الدخول: $error')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openSetup() async {
    if (await _auth.hasAnyUser()) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content:Text('تم إعداد النظام مسبقاً.')),
      );
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder:(_) => const InstallationSetupScreen()),
    );
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection:TextDirection.rtl,
    child:Scaffold(body:SafeArea(child:Center(
      child:SingleChildScrollView(
        padding:const EdgeInsets.all(24),
        child:ConstrainedBox(
          constraints:const BoxConstraints(maxWidth:420),
          child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            const Icon(Icons.router_rounded,size:64),
            const SizedBox(height:16),
            Text('NaeemSoft Network',textAlign:TextAlign.center,
              style:Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height:8),
            const Text('تسجيل دخول إدارة الشبكة',textAlign:TextAlign.center),
            const SizedBox(height:28),
            TextField(
              controller:_usernameController,
              textInputAction:TextInputAction.next,
              autofillHints:const [AutofillHints.username],
              decoration:const InputDecoration(
                labelText:'اسم المستخدم',border:OutlineInputBorder(),
                prefixIcon:Icon(Icons.person_outline),
              ),
            ),
            const SizedBox(height:14),
            TextField(
              controller:_passwordController,obscureText:_obscure,
              onSubmitted:(_) => _signIn(),
              autofillHints:const [AutofillHints.password],
              decoration:InputDecoration(
                labelText:'كلمة المرور',border:const OutlineInputBorder(),
                prefixIcon:const Icon(Icons.lock_outline),
                suffixIcon:IconButton(
                  onPressed:() => setState(() => _obscure = !_obscure),
                  icon:Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                ),
              ),
            ),
            const SizedBox(height:20),
            FilledButton(
              onPressed:_busy ? null : _signIn,
              child:_busy
                ? const SizedBox(height:20,width:20,child:CircularProgressIndicator(strokeWidth:2))
                : const Text('دخول'),
            ),
            const SizedBox(height:12),
            TextButton(
              onPressed:_busy ? null : _openSetup,
              child:const Text('إعداد النظام لأول مرة'),
            ),
          ]),
        ),
      ),
    ))),
  );
}
