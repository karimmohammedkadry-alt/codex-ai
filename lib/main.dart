import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/config/app_config.dart';
import 'app/codex_app.dart';
import 'core/logging/app_logger.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  var initialized = false;
  if (AppConfig.hasSupabaseConfig) {
    try {
      await Supabase.initialize(url: AppConfig.supabaseUrl, publishableKey: AppConfig.supabasePublishableKey);
      initialized = true;
    } catch (error, stackTrace) {
      AppLogger.error('Supabase initialization failed', error, stackTrace);
    }
  }
  AppLogger.info('Startup complete; Supabase=$initialized');
  runApp(const ProviderScope(child: CodexApp()));
}
