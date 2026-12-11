import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/config/app_config.dart';
import 'app/codex_app.dart';
import 'core/logging/app_logger.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
    if (_ready) return const CodexApp();
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF087BFF)),
        scaffoldBackgroundColor: const Color(0xFF071426),
        useMaterial3: true,
      ),
      home: Scaffold(
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      color: const Color(0xFF102B4B),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: const Color(0xFF168BFF).withOpacity(.45)),
                    ),
                    child: const Icon(Icons.code_rounded, color: Color(0xFF45A4FF), size: 42),
                  ),
                  const SizedBox(height: 18),
                  const Text('CODEX SYSTEM', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: 1.3)),
                  const SizedBox(height: 8),
                  Text(
                    _failed ? 'تعذر الاتصال بخدمة النظام.' : 'جارٍ تجهيز مساحة العمل والتحقق من الاتصال…',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xFFB8C7D9), fontSize: 13),
                  ),
                  const SizedBox(height: 22),
                  if (_starting || !_failed)
                    const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.5, color: Color(0xFF168BFF))),
                  if (_failed) FilledButton.icon(
                    onPressed: _initialize,
                    icon: const Icon(Icons.refresh_rounded),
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
