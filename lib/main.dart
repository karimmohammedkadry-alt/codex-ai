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
        fontFamily: 'Roboto',
        brightness: Brightness.light,
        scaffoldBackgroundColor: Colors.white,
        colorScheme: const ColorScheme.light(
          primary: Color(0xFF087BFF),
          onPrimary: Colors.white,
          surface: Colors.white,
          onSurface: Color(0xFF14243A),
        ),
        useMaterial3: true,
      ),
      home: const _CodexLoadingScreen(),
    );
  }
}

class _CodexLoadingScreen extends StatelessWidget {
  const _CodexLoadingScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          const Positioned(
            top: -130,
            right: -100,
            child: _SplashGlow(size: 330),
          ),
          const Positioned(
            bottom: -180,
            left: -130,
            child: _SplashGlow(size: 390),
          ),
          SafeArea(
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(28, 22, 28, 0),
                  child: ClipRRect(
                    borderRadius: BorderRadius.all(Radius.circular(8)),
                    child: LinearProgressIndicator(
                      minHeight: 4,
                      backgroundColor: Color(0xFFEAF1F8),
                      valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF087BFF)),
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const _CodexSplashMark(),
                          const SizedBox(height: 24),
                          const Text(
                            'CODEX',
                            style: TextStyle(
                              color: Color(0xFF10233D),
                              fontSize: 38,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 6,
                            ),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'إدارة أذكى. رؤية أوضح.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Color(0xFF52647B),
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 34),
                          const SizedBox(
                            width: 190,
                            child: ClipRRect(
                              borderRadius: BorderRadius.all(Radius.circular(20)),
                              child: LinearProgressIndicator(
                                minHeight: 5,
                                backgroundColor: Color(0xFFEAF1F8),
                                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF087BFF)),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'جارٍ تجهيز النظام…',
                            style: TextStyle(
                              color: Color(0xFF8291A5),
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(bottom: 24),
                  child: Text(
                    'SOFTWARE BUILT TO HELP YOUR BUSINESS GROW',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFFAFBBC9),
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.15,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SplashGlow extends StatelessWidget {
  const _SplashGlow({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              const Color(0xFF087BFF).withOpacity(.075),
              const Color(0xFF087BFF).withOpacity(0),
            ],
          ),
        ),
      ),
    );
  }
}

class _CodexSplashMark extends StatelessWidget {
  const _CodexSplashMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 94,
      height: 94,
      decoration: BoxDecoration(
        color: const Color(0xFFF5F9FF),
        borderRadius: BorderRadius.circular(29),
        border: Border.all(color: const Color(0xFFDCE9F8)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x16087BFF),
            blurRadius: 30,
            offset: Offset(0, 11),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          const Text(
            'C',
            style: TextStyle(
              color: Color(0xFF10233D),
              fontSize: 63,
              fontWeight: FontWeight.w900,
            ),
          ),
          const Positioned(
            right: 13,
            bottom: 17,
            child: Icon(
              Icons.arrow_forward_rounded,
              color: Color(0xFF087BFF),
              size: 22,
            ),
          ),
        ],
      ),
    );
  }
}
