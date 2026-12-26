class AppException {
  final String message;
  final Map<String, dynamic>? errors;

  AppException({required this.message, this.errors});

  String toString() => message;
}

/// Thrown only when a request could not reach the server. Unlike an API
/// validation error, this can safely be queued and retried later.
class NetworkException extends AppException {
  NetworkException({super.message = 'Network error. Please try again.'});
}
