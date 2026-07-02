import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'config/app_router.dart';
import 'services/onesignal_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb) {
    await OneSignalService().initialize();
  }
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'App Flutter',
      // CONFIGURACIÓN DEL TEMA SOLICITADA
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: Colors.white,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF79BDDD)),
      ),
      routerConfig: appRouter,
    );
  }
}
