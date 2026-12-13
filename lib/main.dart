import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/codex_app.dart';
import 'core/config/app_config.dart';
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
                Text(
                  'حدث خطأ أثناء عرض الصفحة',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                ),
                SizedBox(height: 8),
                Text(
                  'أعد تحميل CODEX. إذا استمرت المشكلة، راجع سجل الأخطاء.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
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
  bool _failed = false;
  bool _starting = false;
  Timer? _healthTimer;

  @override
  void dispose() {
    _healthTimer?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    if (_starting || _ready) return;
    setState(() {
      _starting = true;
      _failed = false;
    });

    var connected = false;
    try {
      if (!AppConfig.hasSupabaseConfig) {
        throw StateError('Supabase URL or publishable key is missing.');
      }

      SupabaseClient client;
      try {
        client = Supabase.instance.client;
      } catch (_) {
        await Supabase.initialize(
          url: AppConfig.supabaseUrl,
          publishableKey: AppConfig.supabasePublishableKey,
        ).timeout(const Duration(seconds: 12));
        client = Supabase.instance.client;
      }
      AppLogger.info('Supabase client initialized; savedSession=${client.auth.currentSession != null}');

      // Initialization alone does not prove that the backend is reachable.
      // Require a successful live Supabase Auth health response before opening CODEX.
      final healthUri = Uri.parse(
        '${AppConfig.supabaseUrl.replaceAll(RegExp(r'/+$'), '')}/auth/v1/health',
      );
      final response = await http.get(
        healthUri,
        headers: {'apikey': AppConfig.supabasePublishableKey},
      ).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        throw StateError('Supabase health check returned HTTP ${response.statusCode}.');
      }
      connected = true;
      AppLogger.info('Online-only startup verified against Supabase.');
    } catch (error, stackTrace) {
      AppLogger.error('Online-only startup failed', error, stackTrace);
    }

    if (!mounted) return;
    setState(() {
      _ready = connected;
      _failed = !connected;
      _starting = false;
    });
    if (connected) _startOnlineMonitor();
  }

  void _startOnlineMonitor() {
    _healthTimer?.cancel();
    _healthTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      _verifyOnlineSession();
    });
  }

  Future<void> _verifyOnlineSession() async {
    if (_starting || !_ready) return;
    try {
      final uri = Uri.parse(
        '${AppConfig.supabaseUrl.replaceAll(RegExp(r'/+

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
              ? 'لا يمكن فتح CODEX بدون اتصال مباشر بالخادم. تحقق من الإنترنت وإعدادات الاتصال ثم أعد المحاولة.'
              : 'جارٍ الاتصال بخدمات CODEX والتحقق من جاهزية الخادم…',
        ),
        floatingActionButton: _failed
            ? FloatingActionButton.extended(
                onPressed: _starting ? null : _initialize,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('إعادة الاتصال'),
              )
            : null,
      ),
    );
  }
}
), '')}/auth/v1/health',
      );
      final response = await http.get(
        uri,
        headers: {'apikey': AppConfig.supabasePublishableKey},
      ).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) {
        throw StateError('Supabase health check returned HTTP ${response.statusCode}.');
      }
    } catch (error, stackTrace) {
      AppLogger.error('Online session lost; locking CODEX workspace', error, stackTrace);
      _healthTimer?.cancel();
      if (!mounted) return;
      setState(() {
        _ready = false;
        _failed = true;
        _starting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) return const CodexApp();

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
              ? 'لا يمكن فتح CODEX بدون اتصال مباشر بالخادم. تحقق من الإنترنت وإعدادات الاتصال ثم أعد المحاولة.'
              : 'جارٍ الاتصال بخدمات CODEX والتحقق من جاهزية الخادم…',
        ),
        floatingActionButton: _failed
            ? FloatingActionButton.extended(
                onPressed: _starting ? null : _initialize,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('إعادة الاتصال'),
              )
            : null,
      ),
    );
  }
}
