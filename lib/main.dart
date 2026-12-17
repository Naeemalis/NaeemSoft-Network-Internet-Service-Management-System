import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'data/local/app_database.dart';
import 'features/auth/auth_repository.dart';
import 'features/auth/installation_setup_screen.dart';
import 'features/auth/login_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const NaeemSoftNetworkApp());
}

class NaeemSoftNetworkApp extends StatelessWidget {
  const NaeemSoftNetworkApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'NaeemSoft Network',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorSchemeSeed: const Color(0xFF176B87),
      fontFamily: 'Arial',
    ),
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar'), Locale('en'), Locale('fr')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: const InstallationGate(),
  );
}

class InstallationGate extends StatelessWidget {
  const InstallationGate({super.key});

  Future<bool> _isConfigured() async {
    await AppDatabase.instance.database;
    return AuthRepository().hasAnyUser();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _isConfigured(),
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('تعذر فتح قاعدة البيانات المحلية: ${snapshot.error}'),
              ),
            ),
          ),
        );
      }
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        );
      }
      return snapshot.data == true
          ? const LoginScreen()
          : const InstallationSetupScreen();
    },
  );
}
