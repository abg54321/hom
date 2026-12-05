class AppError implements Exception {
  final String message;
  final String? code;
  final Object? cause;

  const AppError(this.message, {this.code, this.cause});

  @override
  String toString() => code != null ? '[$code] $message' : message;
}
