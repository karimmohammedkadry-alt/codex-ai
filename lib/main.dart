import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/config/app_config.dart';
import 'app/codex_app.dart';
import 'core/logging/app_logger.dart';
import 'core/widgets/codex_loading_skeleton.dart';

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
        color: const Color(0xFF071426),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: const [
                Icon(Icons.warning_amber_rounded, color: Color(0xFF168BFF), size: 44),
                SizedBox(height: 14),
                Text('حدث خطأ أثناء عرض الصفحة', textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                SizedBox(height: 8),
                Text('أعد تحميل CODEX. إذا استمرت المشكلة، راجع سجل الأخطاء.',
                    textAlign: TextAlign.center, style: TextStyle(color: Colors.white70)),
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
  bool _failed = false;
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    if (_starting) return;
    setState(() {
      _starting = true;
      _failed = false;
    });
    var initialized = false;
    if (!AppConfig.hasSupabaseConfig) {
      initialized = true; // The public landing page and login can still render.
    } else {
      try {
        try {
          Supabase.instance.client;
        } catch (_) {
          await Supabase.initialize(
            url: AppConfig.supabaseUrl,
            publishableKey: AppConfig.supabasePublishableKey,
          ).timeout(const Duration(seconds: 12));
        }
        initialized = true;
      } catch (error, stackTrace) {
        AppLogger.error('Supabase initialization failed or timed out', error, stackTrace);
      }
    }
    if (!mounted) return;
    // Never hold the entire application behind a network-dependent startup gate.
    // The landing page remains available; authentication reports unavailable state.
    setState(() {
      _ready = true;
      _failed = !initialized;
      _starting = false;
    });
    AppLogger.info('Startup UI released; Supabase=$initialized');
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) return CodexApp(startupFailed: _failed, onRetryStartup: _initialize);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF087BFF)),
        scaffoldBackgroundColor: const Color(0xFF071426),
        useMaterial3: true,
      ),
      home: Scaffold(
        body: CodexLoadingSkeleton(
          title: 'CODEX SYSTEM',
          subtitle: _failed
              ? 'تعذر الاتصال بالخدمة. يمكنك إعادة المحاولة.'
              : 'جارٍ تجهيز مساحة العمل والتحقق من الاتصال…',
        ),
        floatingActionButton: _failed
            ? FloatingActionButton.extended(
                onPressed: _initialize,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('إعادة المحاولة'),
              )
            : null,
      ),
    );
  }
}
