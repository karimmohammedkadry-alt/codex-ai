import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/codex_app.dart';
import 'core/config/app_config.dart';
import 'core/logging/app_logger.dart';

void main() {
  runZonedGuarded(() {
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
                  style: TextStyle(
                    color: Colors.black87,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'أعد فتح CODEX. إذا استمرت المشكلة، تواصل مع مسؤول النظام.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.black54),
                ),
              ],
            ),
          ),
        ),
      );
  runApp(const ProviderScope(child: _StartupGate()));
  }, (error, stackTrace) {
    AppLogger.error('Uncaught asynchronous zone error', error, stackTrace);
  });
}

class _StartupGate extends StatefulWidget {
  const _StartupGate();

  @override
  State<_StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<_StartupGate> {
  bool _ready = false;
  bool _starting = false;
  String? _startupError;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    if (_starting || _ready) return;
    setState(() {
      _starting = true;
      _startupError = null;
    });

    try {
      if (!AppConfig.hasSupabaseConfig) {
        throw StateError('Supabase URL or publishable key is missing.');
      }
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
    } catch (error, stackTrace) {
      AppLogger.error('Supabase client initialization failed', error, stackTrace);
      if (!mounted) return;
      setState(() {
        _startupError = 'تعذر تهيئة الاتصال بالخدمة. تحقق من الاتصال والإعدادات ثم حاول مرة أخرى.';
        _starting = false;
      });
      return;
    }

    if (!mounted) return;
    setState(() {
      _ready = true;
      _starting = false;
      _startupError = null;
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
          primary: Color(0xFF2563EB),
          onPrimary: Colors.white,
          surface: Colors.white,
          onSurface: Color(0xFF14243A),
        ),
        useMaterial3: true,
      ),
      home: _startupError == null
          ? const _CodexLoadingScreen()
          : _CodexStartupErrorScreen(
              message: _startupError!,
              onRetry: _starting ? null : _initialize,
            ),
    );
  }
}

class _CodexStartupErrorScreen extends StatelessWidget {
  const _CodexStartupErrorScreen({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off_outlined, size: 48, color: Color(0xFF2563EB)),
                  const SizedBox(height: 18),
                  const Text(
                    'تعذر بدء CODEX',
                    style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 10),
                  Text(message, textAlign: TextAlign.center),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh),
                    label: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CodexLoadingScreen extends StatefulWidget {
  const _CodexLoadingScreen();

  @override
  State<_CodexLoadingScreen> createState() => _CodexLoadingScreenState();
}

class _CodexLoadingScreenState extends State<_CodexLoadingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmer;

  @override
  void initState() {
    super.initState();
    _shimmer = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1450),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _shimmer.stop();
      _shimmer.value = 0.5;
    } else if (!_shimmer.isAnimating) {
      _shimmer.repeat();
    }
  }

  @override
  void dispose() {
    _shimmer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: AnimatedBuilder(
                animation: _shimmer,
                builder: (context, child) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 62,
                      height: 62,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(19),
                        border: Border.all(color: const Color(0xFFDBEAFE)),
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        'C',
                        style: TextStyle(
                          color: Color(0xFF2563EB),
                          fontSize: 44,
                          height: 1,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const SizedBox(height: 34),
                    Row(
                      children: [
                        _SkeletonBlock(
                          width: 142,
                          height: 18,
                          progress: _shimmer.value,
                        ),
                        const Spacer(),
                        _SkeletonBlock(
                          width: 76,
                          height: 18,
                          progress: _shimmer.value,
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        for (var i = 0; i < 3; i++) ...[
                          Expanded(
                            child: _SkeletonBlock(
                              height: 88,
                              radius: 14,
                              progress: _shimmer.value,
                            ),
                          ),
                          if (i != 2) const SizedBox(width: 12),
                        ],
                      ],
                    ),
                    const SizedBox(height: 22),
                    _SkeletonBlock(
                      height: 164,
                      radius: 16,
                      progress: _shimmer.value,
                    ),
                    const SizedBox(height: 22),
                    for (var i = 0; i < 3; i++) ...[
                      Row(
                        children: [
                          _SkeletonBlock(
                            width: 42,
                            height: 42,
                            radius: 12,
                            progress: _shimmer.value,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _SkeletonBlock(
                                  width: 190 - (i * 18),
                                  height: 12,
                                  progress: _shimmer.value,
                                ),
                                const SizedBox(height: 8),
                                _SkeletonBlock(
                                  width: 118,
                                  height: 9,
                                  progress: _shimmer.value,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (i != 2) const SizedBox(height: 16),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SkeletonBlock extends StatelessWidget {
  const _SkeletonBlock({
    this.width,
    required this.height,
    required this.progress,
    this.radius = 9,
  });

  final double? width;
  final double height;
  final double progress;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final shift = (progress * 2) - 1;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment(shift - 1, 0),
          end: Alignment(shift + 1, 0),
          colors: const [
            Color(0xFFF1F5F9),
            Color(0xFFE5EDF7),
            Color(0xFFF1F5F9),
          ],
          stops: const [0.1, 0.5, 0.9],
        ),
      ),
    );
  }
}
