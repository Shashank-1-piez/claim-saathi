import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/app_state.dart';
import 'core/config.dart';
import 'models/chat_log.dart';
import 'core/theme.dart';
import 'screens/home_screen.dart';
import 'services/backend.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (AppConfig.backendConfigured) {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabaseAnonKey,
    );
    Backend.i.warmup();
  } else {
    debugPrint('⚠️ No SUPABASE_URL/ANON_KEY: run with --dart-define-from-file=.env');
  }
  await AppState.i.load(); // the policy (and last bill check) saved last time
  await ChatLog.i.load(); // the conversation so far
  runApp(const ClaimSaathiApp());
}

class ClaimSaathiApp extends StatelessWidget {
  const ClaimSaathiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppInfo.name,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: const HomeScreen(),
    );
  }
}
