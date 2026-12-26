import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/config/app_config.dart';
import 'core/theme/app_theme.dart';
import 'features/vault/vault_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabaseAnonKey,
  );

  runApp(const SimpleVaultApp());
}

class SimpleVaultApp extends StatelessWidget {
  const SimpleVaultApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Penyimpanan File PT & Folder',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: const VaultPage(),
    );
  }
}
