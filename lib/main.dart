import 'package:flutter/material.dart';

import 'features/auth/login_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const NaeemSoftNetworkApp());
}

class NaeemSoftNetworkApp extends StatelessWidget {
  const NaeemSoftNetworkApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NaeemSoft Network',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF176B87),
        fontFamily: 'Arial',
      ),
      locale: const Locale('ar'),
      supportedLocales: const [
        Locale('ar'),
        Locale('en'),
        Locale('fr'),
      ],
      home: const LoginScreen(),
    );
  }
}
