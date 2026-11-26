/// Stable, UI-safe error representation used across features.
class AppFailure {
  const AppFailure({required this.code, required this.message, this.cause});

  final String code;
  final String message;
  final Object? cause;

  @override
  String toString() => 'AppFailure($code): $message';
}


class AppErrorMapper {
  AppErrorMapper._();


  static AppFailure from(Object error) => AppFailure(
        code: 'unexpected',
        message: 'حدث خطأ غير متوقع. حاول مرة أخرى.',
        cause: error,
      );
}
