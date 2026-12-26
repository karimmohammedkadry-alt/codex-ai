import 'package:flutter/foundation.dart';

enum AppLogLevel { warning, error }

class AppLogEntry {
  const AppLogEntry({required this.id, required this.level, required this.message, required this.details, required this.location, required this.cause, required this.recommendation, required this.firstOccurredAt, required this.occurredAt, required this.occurrences});
  final int id;
  final AppLogLevel level;
  final String message;
  final String details;
  final String location;
  final String cause;
  final String recommendation;
  final DateTime firstOccurredAt;
  final DateTime occurredAt;
  final int occurrences;
}

/// In-memory diagnostic buffer for the current app session only.
class AppLogger {
  AppLogger._();
  static const int _maxEntries = 500;
  static int _nextId = 0;
  static final List<AppLogEntry> _entries = [];
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);
  static List<AppLogEntry> get entries => List.unmodifiable(_entries.reversed.toList(growable: false));

  static void info(String message) {
    if (kDebugMode) debugPrint('[CODEX][INFO] $message');
  }

  static void warning(String message, [Object? error, StackTrace? stackTrace]) {
    _record(AppLogLevel.warning, message, error, stackTrace);
    if (kDebugMode) debugPrint('[CODEX][WARN] $message');
  }

  static void error(String message, [Object? error, StackTrace? stackTrace]) {
    _record(AppLogLevel.error, message, error, stackTrace);
    if (kDebugMode) {
      debugPrint('[CODEX][ERROR] $message${error == null ? '' : ': ${_redact(error.toString())}'}');
      if (stackTrace != null) debugPrintStack(stackTrace: stackTrace);
    }
  }

  static void clearSessionEntries() {
    _entries.clear();
    revision.value++;
  }

  static void _record(AppLogLevel level, String message, Object? error, StackTrace? stackTrace) {
    final details = _redact(error?.toString() ?? '');
    final cleanMessage = _redact(message);
    final trace = stackTrace?.toString() ?? '';
    final location = _findLocation(trace);
    final diagnosis = _diagnose('$cleanMessage $details');
    final now = DateTime.now();
    final existingIndex = _entries.indexWhere((entry) =>
        entry.level == level &&
        entry.message == cleanMessage &&
        entry.details == details &&
        entry.location == location);
    if (existingIndex >= 0) {
      final previous = _entries.removeAt(existingIndex);
      _entries.add(AppLogEntry(
        id: previous.id,
        level: level,
        message: cleanMessage,
        details: details,
        location: location,
        cause: diagnosis.$1,
        recommendation: diagnosis.$2,
        firstOccurredAt: previous.firstOccurredAt,
        occurredAt: now,
        occurrences: previous.occurrences + 1,
      ));
    } else {
      _entries.add(AppLogEntry(
        id: ++_nextId,
        level: level,
        message: cleanMessage,
        details: details,
        location: location,
        cause: diagnosis.$1,
        recommendation: diagnosis.$2,
        firstOccurredAt: now,
        occurredAt: now,
        occurrences: 1,
      ));
    }
    if (_entries.length > _maxEntries) _entries.removeAt(0);
    revision.value++;
  }

  static String _findLocation(String trace) {
    final match = RegExp(r'(package:codex_system/[^\s)]+|lib/[^\s)]+)').firstMatch(trace);
    if (match == null) return 'الموقع غير متاح في تفاصيل الخطأ';
    return match.group(1)!.replaceFirst('package:codex_system/', '');
  }

  static (String, String) _diagnose(String input) {
    final value = input.toLowerCase();
    if (value.contains('socket') || value.contains('network') || value.contains('connection')) {
      return ('تعذر الوصول إلى الخدمة أو انقطع الاتصال بالشبكة.', 'تحقق من اتصال الإنترنت وحالة الخدمة، ثم أعد المحاولة.');
    }
    if (value.contains('timeout')) return ('انتهت مهلة انتظار استجابة الخدمة.', 'تحقق من سرعة الاتصال واستجابة الخدمة، ثم أعد المحاولة.');
    if (value.contains('permission') || value.contains('forbidden') || value.contains('rls')) {
      return ('العملية لا تملك صلاحية الوصول المطلوبة.', 'راجع صلاحيات الدور وسياسات الوصول، وتأكد من أن المستخدم مخوّل للعملية.');
    }
    if (value.contains('auth') || value.contains('jwt') || value.contains('session')) {
      return ('تعذر التحقق من جلسة المستخدم أو انتهت صلاحيتها.', 'تحقق من حالة الجلسة، ثم سجّل الدخول مجددًا إذا لزم الأمر.');
    }
    if (value.contains('not found') || value.contains('does not exist')) {
      return ('المورد المطلوب غير موجود أو لم يعد متاحًا.', 'تحقق من مسار المورد وإعداده، ثم أعد المحاولة.');
    }
    if (value.contains('format') || value.contains('parse') || value.contains('type')) {
      return ('تعذر قراءة البيانات أو تحويلها إلى الصيغة المتوقعة.', 'راجع شكل البيانات والقيم المرسلة قبل إعادة تنفيذ العملية.');
    }
    return ('لم يتم تحديد السبب تلقائيًا؛ يلزم فحص تفاصيل الخطأ ومكان حدوثه.', 'افتح التفاصيل، راجع موضع الخطأ والسياق المرتبط به، ثم أعد المحاولة بعد معالجة السبب.');
  }

  static String _redact(String value) => value
      .replaceAll(RegExp(r'(bearer\s+)[a-z0-9._~-]+', caseSensitive: false), r'$1[REDACTED]')
      .replaceAll(RegExp(r'(password|token|secret|client[_-]?secret|code_verifier|api[_-]?key|apikey|authorization)(\s*[:=]\s*)[^,;\s]+', caseSensitive: false), r'$1$2[REDACTED]')
      .replaceAll(RegExp(r'([?&](?:access_token|refresh_token|token|api_key|apikey|client_secret|code_verifier|key|signature|password|code|state)=)[^&#\s]+', caseSensitive: false), r'$1[REDACTED]')
      .replaceAll(RegExp(r'(://[^:/@\s]+:)[^@/\s]+@'), r'$1[REDACTED]@')
      .replaceAll(RegExp(r'eyJ[a-zA-Z0-9_-]{20,}\.[a-zA-Z0-9_-]{10,}\.[a-zA-Z0-9_-]{10,}'), '[REDACTED_TOKEN]');
}
