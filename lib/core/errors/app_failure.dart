import 'package:supabase_flutter/supabase_flutter.dart';

/// Stable, UI-safe error representation used across features.
/// Keep provider/database details in [cause], never in user-facing messages.
class AppFailure {
  const AppFailure({
    required this.code,
    required this.message,
    this.cause,
    this.retryable = false,
  });

  final String code;
  final String message;
  final Object? cause;
  final bool retryable;

  @override
  String toString() => 'AppFailure($code): $message';
}

class AppErrorMapper {
  AppErrorMapper._();

  static AppFailure from(Object error) {
    if (error is AuthException) {
      return AppFailure(
        code: 'authentication',
        message: 'تعذر تسجيل الدخول. راجع اسم المستخدم وكلمة المرور.',
        cause: error,
      );
    }

    if (error is PostgrestException) {
      final code = error.code ?? '';
      if (code == '42501') {
        return AppFailure(
          code: 'permission_denied',
          message: 'ليست لديك صلاحية لتنفيذ هذا الإجراء.',
          cause: error,
        );
      }
      if (code == '23505') {
        return AppFailure(
          code: 'duplicate',
          message: 'هذه البيانات مسجلة بالفعل.',
          cause: error,
        );
      }
      if (code == '23503') {
        return AppFailure(
          code: 'related_record',
          message: 'لا يمكن تنفيذ الإجراء بسبب بيانات مرتبطة بهذا السجل.',
          cause: error,
        );
      }
      return AppFailure(
        code: 'database',
        message: 'تعذر حفظ البيانات أو تحميلها. حاول مرة أخرى.',
        cause: error,
        retryable: true,
      );
    }

    return AppFailure(
      code: 'unexpected',
      message: 'حدث خطأ غير متوقع. حاول مرة أخرى.',
      cause: error,
      retryable: true,
    );
  }
}
