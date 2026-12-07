import 'api_error_code.dart';
import 'api_failure.dart';

/// Whether a request that failed with [failure] certainly changed nothing on
/// the server, so it can be shown as failed and retried freely. Otherwise
/// its outcome is unknown: the request may have been carried out and only
/// the answer lost (a timeout, a lost connection, a 5xx), and the screen
/// must say so honestly instead of claiming a failure.
///
/// Definite: a refusal below 500 (the server checks before it changes
/// anything), a request that never left (the session had ended, the
/// connection was not secure, the token could not be read), and the codes
/// in [alsoDefinite] (5xx codes a feature knows store nothing, such as
/// AI_UNAVAILABLE). Never definite: the codes in [neverDefinite] (such as
/// IDEMPOTENCY_IN_PROGRESS: the first attempt is still running).
bool definitelyNoEffect(
  ApiFailure failure, {
  Set<ApiErrorCode> alsoDefinite = const {},
  Set<ApiErrorCode> neverDefinite = const {},
}) => switch (failure) {
  ApiHttpFailure(:final code) when neverDefinite.contains(code) => false,
  ApiHttpFailure(:final code) when alsoDefinite.contains(code) => true,
  ApiHttpFailure(:final statusCode) => statusCode < 500,
  SessionEndedFailure() || InsecureConnectionFailure() || SecureStorageFailure() => true,
  _ => false,
};
