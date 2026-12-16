import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/codex_app.dart';
import 'core/config/app_config.dart';
import 'core/logging/app_logger.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    AppLogger.error('Flutter framework error', details.exception, details.stack);
  };
  PlatformDispatcher.instance.onError = (error, stackTrace) {
    AppLogger.error('Uncaught platform error', error, stackTrace);
    return true;
  };
  ErrorWidget.builder = (details) => Material(
        color: Colors.white,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: const [
                Icon(Icons.warning_amber_rounded, color: Colors.black87, size: 44),
                SizedBox(height: 14),
                Text(
                  'حدث خطأ أثناء عرض الصفحة',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.black87, fontSize: 18, fontWeight: FontWeight.w800),
                ),
                SizedBox(height: 8),
                Text(
                  'أعد تحميل CODEX. إذا استمرت المشكلة، راجع سجل الأخطاء.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.black54),
                ),
              ],
            ),
          ),
        ),
      );
  runApp(const ProviderScope(child: _StartupGate()));
}

class _StartupGate extends StatefulWidget {
  const _StartupGate();

  @override
  State<_StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<_StartupGate> {
  bool _ready = false;
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    if (_starting || _ready) return;
    setState(() => _starting = true);

    try {
      if (AppConfig.hasSupabaseConfig) {
        try {
          Supabase.instance.client;
        } catch (_) {
          await Supabase.initialize(
            url: AppConfig.supabaseUrl,
            publishableKey: AppConfig.supabasePublishableKey,
          ).timeout(const Duration(seconds: 12));
        }
        final client = Supabase.instance.client;
        AppLogger.info(
          'Supabase client initialized; savedSession=${client.auth.currentSession != null}',
        );
      } else {
        AppLogger.error('Supabase URL or publishable key is missing.');
      }
    } catch (error, stackTrace) {
      // Do not block the login screen on a network health check. Authentication
      // will show a recoverable connection message when the user signs in.
      AppLogger.error('Supabase client initialization failed', error, stackTrace);
    }

    if (!mounted) return;
    setState(() {
      _ready = true;
      _starting = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) return const CodexApp();

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF07172D),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF087BFF),
          onPrimary: Colors.white,
          surface: Color(0xFF07172D),
          onSurface: Colors.white,
        ),
        useMaterial3: true,
      ),
      home: const Scaffold(
        backgroundColor: const Color(0xFF07172D),
        body: Column(
          children: [
            LinearProgressIndicator(
              minHeight: 3,
              backgroundColor: Color(0xFF203B5C),
              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF58A9FF)),
            ),
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'CODEX',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 5,
                      ),
                    ),
                    SizedBox(height: 9),
                    Text(
                      'جارٍ تجهيز النظام…',
                      style: TextStyle(color: Color(0xFFB9CBE0), fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
