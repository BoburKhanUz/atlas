import '../format/wait_text.dart';
import 'api_error_code.dart';
import 'api_failure.dart';

/// What a failure says to people beyond its usual text
/// ([ApiFailure.userMessage]).
extension ApiFailureWords on ApiFailure {
  /// The server's own words, when they look like a sentence for people (a
  /// wrong code's message counts the tries left); null otherwise.
  String? get serverText {
    final self = this;
    final text = self is ApiHttpFailure ? self.serverMessage?.trim() : null;
    return text == null || text.isEmpty || text.length > 200 ? null : text;
  }

  /// How long a RATE_LIMITED answer said to wait (its Retry-After); null for
  /// any other failure or when it named no wait.
  Duration? get rateLimitWait => switch (this) {
    ApiHttpFailure(code: ApiErrorCode.rateLimited, :final retryAfter) => retryAfter,
    _ => null,
  };

  /// "Juda ko‘p urinish. 45 soniyadan so‘ng qayta urinib ko‘ring." for a
  /// RATE_LIMITED answer that named its wait; null otherwise.
  String? get tooManyTriesMessage {
    final wait = rateLimitWait;
    return wait == null ? null : tooManyTriesText(wait);
  }
}
