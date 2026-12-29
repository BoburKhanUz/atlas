import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;

import '../logging/app_log.dart';
import '../session/signed_out_reason.dart';
import 'api_error_code.dart';
import 'user_messages.dart';

/// Every failed API call surfaces as exactly one [ApiFailure]. Screens show
/// [userMessage] — never an exception's text or the raw response.
@immutable
sealed class ApiFailure implements Exception {
  const ApiFailure();

  /// Friendly Uzbek text for the UI.
  String get userMessage;

  /// Whether repeating the same request later can succeed.
  bool get retryable;

  /// How long the server asked us to wait, if it did.
  Duration? get retryAfter => null;

  /// The answer was lost after the request may have gone out (the connection
  /// broke, nothing came in time, a gateway gave up waiting), so the server
  /// may have carried it out. False when it never left the phone, or when the
  /// API itself said what happened.
  bool get mayHaveArrived => false;

  /// This failure for a request that was never sent because another one
  /// failed first (the token refresh): nothing of its own can have arrived.
  ApiFailure get unsent => switch (this) {
    NoNetworkFailure() => const NoNetworkFailure(),
    ApiUnreachableFailure() => const ApiUnreachableFailure(),
    TimeoutFailure(:final phase) => TimeoutFailure(phase),
    UnexpectedResponseFailure(:final statusCode, :final reason) => UnexpectedResponseFailure(
      statusCode: statusCode,
      reason: reason,
    ),
    _ => this,
  };

  /// An admin blocked the account: the 403 ACCOUNT_BLOCKED answer itself, or
  /// the session it ended. The account exists; the user cannot use it.
  bool get isAccountBlocked => switch (this) {
    ApiHttpFailure(code: ApiErrorCode.accountBlocked) || SessionEndedFailure(reason: SignedOutReason.blocked) => true,
    _ => false,
  };

  /// The section is Premium-only, or the free wardrobe is full (403
  /// PREMIUM_REQUIRED or WARDROBE_LIMIT_REACHED, B11): the screen shows
  /// [userMessage] in place of its content, without a retry.
  bool get needsPremium => switch (this) {
    ApiHttpFailure(kind: ApiErrorKind.premiumRequired) => true,
    _ => false,
  };

  @override
  String toString() => '$runtimeType(${describe()})';

  /// Log-safe description (no URLs, headers or bodies).
  String describe();
}

/// The device has no network connection at all.
final class NoNetworkFailure extends ApiFailure {
  const NoNetworkFailure({this.mayHaveArrived = false});
  @override
  final bool mayHaveArrived;
  @override
  String get userMessage => UserMessages.noNetwork;
  @override
  bool get retryable => true;
  @override
  String describe() => 'no network';
}

/// The device is online but the API could not be reached (DNS, refused or
/// reset connection, proxy/captive portal).
final class ApiUnreachableFailure extends ApiFailure {
  const ApiUnreachableFailure({this.mayHaveArrived = false});
  @override
  final bool mayHaveArrived;
  @override
  String get userMessage => UserMessages.apiUnreachable;
  @override
  bool get retryable => true;
  @override
  String describe() => 'api unreachable';
}

/// Connect, send or receive took longer than the configured timeout. The
/// request may or may not have reached the server.
final class TimeoutFailure extends ApiFailure {
  const TimeoutFailure(this.phase, {this.mayHaveArrived = false});
  final String phase;
  @override
  final bool mayHaveArrived;
  @override
  String get userMessage => UserMessages.timeout;
  @override
  bool get retryable => true;
  @override
  String describe() => 'timeout ($phase)';
}

/// TLS failed (certificate). Never retried; never bypassed.
final class InsecureConnectionFailure extends ApiFailure {
  const InsecureConnectionFailure();
  @override
  String get userMessage => UserMessages.insecure;
  @override
  bool get retryable => false;
  @override
  String describe() => 'bad certificate';
}

/// The caller cancelled the request.
final class CancelledFailure extends ApiFailure {
  const CancelledFailure();
  @override
  String get userMessage => UserMessages.cancelled;
  @override
  bool get retryable => false;
  @override
  String describe() => 'cancelled';
}

/// A field error from VALIDATION_ERROR (`details[]`).
@immutable
class FieldError {
  const FieldError(this.path, this.message);
  final String path;
  final String message;

  @override
  bool operator ==(Object other) => other is FieldError && other.path == path && other.message == message;
  @override
  int get hashCode => Object.hash(path, message);
}

/// The API answered with an error status.
final class ApiHttpFailure extends ApiFailure {
  const ApiHttpFailure({
    required this.statusCode,
    required this.code,
    this.rawCode,
    this.serverMessage,
    this.requestId,
    this.retryAfter,
    this.fieldErrors = const [],
  });

  final int statusCode;
  final ApiErrorCode code;

  /// The code string as sent (kept when [code] is [ApiErrorCode.unknown]).
  final String? rawCode;

  /// `ErrorResponse.error` — the backend's own (Uzbek) message. Shown only
  /// for validation/conflict errors where it is the most specific text.
  final String? serverMessage;

  /// `ErrorResponse.requestId` — shown in error details for support.
  final String? requestId;

  @override
  final Duration? retryAfter;

  final List<FieldError> fieldErrors;

  ApiErrorKind get kind => code.kind;

  @override
  bool get retryable => code == ApiErrorCode.unknown ? statusCode >= 500 : kind.retryable;

  @override
  String get userMessage => UserMessages.forHttp(this);

  @override
  String describe() =>
      'HTTP $statusCode ${code == ApiErrorCode.unknown ? (rawCode ?? '-') : code.wire}'
      '${requestId == null ? '' : ' requestId=$requestId'}'
      '${retryAfter == null ? '' : ' retryAfter=${retryAfter!.inMilliseconds}ms'}';
}

/// The API answered with something that is not the documented contract
/// (e.g. HTML from a proxy, or a body that does not parse).
final class UnexpectedResponseFailure extends ApiFailure {
  const UnexpectedResponseFailure({this.statusCode, required this.reason, this.mayHaveArrived = false});
  final int? statusCode;
  final String reason;
  @override
  final bool mayHaveArrived;
  @override
  String get userMessage => UserMessages.unexpected;
  @override
  bool get retryable => statusCode == null || statusCode! >= 500;
  @override
  String describe() => 'unexpected response ${statusCode ?? '-'}: $reason';
}

/// The session can no longer be used (terminal refresh answer, logout, or
/// no session at all): the request was not sent or not retried. The app is
/// already on its way to the sign-in screen.
final class SessionEndedFailure extends ApiFailure {
  const SessionEndedFailure(this.reason);
  final SignedOutReason reason;
  @override
  String get userMessage => UserMessages.forSignedOut(reason) ?? UserMessages.signInRequired;
  @override
  bool get retryable => false;
  @override
  String describe() => 'session ended (${reason.name})';
}

/// Secure storage refused to read or save the session. Nothing was
/// claimed as signed in.
final class SecureStorageFailure extends ApiFailure {
  const SecureStorageFailure(this.operation);
  final String operation;
  @override
  String get userMessage => UserMessages.secureStorage;
  @override
  bool get retryable => true;
  @override
  String describe() => 'secure storage $operation failed';
}

/// Something other than an API answer failed: a bug or a platform error.
/// Screens show the generic message with a retry instead of staying on
/// "loading"; the error itself is logged by type and reported.
final class UnexpectedErrorFailure extends ApiFailure {
  const UnexpectedErrorFailure(this.type);

  /// The runtime type of the original error (its message may hold data).
  final String type;
  @override
  String get userMessage => UserMessages.unexpectedError;
  @override
  bool get retryable => true;
  @override
  String describe() => 'unexpected client error: $type';
}

/// Where [failureOf] sends unexpected errors (main.dart points it at the
/// crash reporter; a no-op in tests).
abstract final class UnexpectedErrors {
  static void Function(Object error, StackTrace stack) report = _ignore;
  static void _ignore(Object error, StackTrace stack) {}
}

/// The [ApiFailure] for anything a request or a state update threw: an
/// [ApiFailure] as is, anything else as [UnexpectedErrorFailure] after it is
/// logged and reported. Controllers catch everything through this, so no
/// screen is left on "loading" by an error nobody expected.
ApiFailure failureOf(Object error, StackTrace stack) {
  if (error is ApiFailure) return error;
  AppLog.error('unexpected error', error);
  UnexpectedErrors.report(error, stack);
  return UnexpectedErrorFailure(error.runtimeType.toString());
}

/// A step on the device (camera, gallery, image preparation) failed. A
/// platform refusal (no camera, an unreadable file) is expected and only
/// logged with its code; anything else is a bug and is logged and reported
/// like [failureOf].
void logDeviceFailure(String step, Object error, StackTrace stack) {
  if (error is PlatformException) {
    AppLog.warn('$step failed (platform: ${error.code})');
  } else {
    AppLog.warn('$step failed');
    failureOf(error, stack);
  }
}
