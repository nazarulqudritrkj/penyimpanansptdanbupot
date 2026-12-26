import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/config/app_config.dart';
import 'core/state/app_controller.dart';
import 'core/theme/app_theme.dart';
import 'features/shell/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final isConfigured = AppConfig.isSupabaseConfigured;
  SupabaseClient? supabaseClient;

  if (isConfigured) {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabaseAnonKey,
    );
    supabaseClient = Supabase.instance.client;
  }

  runApp(
    ChangeNotifierProvider(
      create: (_) => AppController(
        supabaseClient: supabaseClient,
        isDemoMode: !isConfigured,
      )..initialize(),
      child: const TaxVaultApp(),
    ),
  );
}

class TaxVaultApp extends StatelessWidget {
  const TaxVaultApp({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<AppController>();

    return MaterialApp(
      title: 'TaxVault Indonesia — Arsip SPT & Bupot',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: ctrl.isLoading && !ctrl.isAuthenticated
          ? const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            )
          : const AppShell(),
    );
  }
}
