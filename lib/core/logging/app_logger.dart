import 'package:flutter/foundation.dart';

/// Small logging facade. Production logs are intentionally terse.
class AppLogger {
  AppLogger._();

  static void info(String message) {
    if (kDebugMode) debugPrint('[CODEX][INFO] $message');
  }

  static void warning(String message) {
    if (kDebugMode) debugPrint('[CODEX][WARN] $message');
  }

  static void error(String message, [Object? error, StackTrace? stackTrace]) {
    if (kDebugMode) {
      debugPrint('[CODEX][ERROR] $message${error == null ? '' : ': $error'}');
      if (stackTrace != null) debugPrintStack(stackTrace: stackTrace);
    }
  }
}
