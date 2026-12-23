import 'package:flutter/foundation.dart';

import '../../../core/format/wait_text.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/failure_words.dart';
import 'auth_messages.dart';

/// The step where the user types a code e-mailed to them (B9): at
/// registration and in the password reset. The notifier of each flow holds
/// one; the rules for its failures are shared here.
@immutable
class EmailCodeState {
  const EmailCodeState({
    required this.email,
    this.resendAt,
    this.busy = false,
    this.error,
    this.codeRejected = false,
    this.codeResets = 0,
    this.ended = false,
  });

  /// The address the code went to, as the server stores it.
  final String email;

  /// From when a new code may be asked for; null when it may be at once.
  final DateTime? resendAt;

  /// A request of this step runs (checking the code, a new code).
  final bool busy;

  /// Why the last action failed, in Uzbek; under the boxes when
  /// [codeRejected], otherwise above them.
  final String? error;

  /// The server said the code is wrong: the boxes are red until the user
  /// types again.
  final bool codeRejected;

  /// Counts the times the typed code must be emptied (it expired, or a new
  /// one was sent): the screen clears its boxes when this changes.
  final int codeResets;

  /// The server said this code can no longer be used (it expired, was used,
  /// or took its fifth wrong try): coming back to the step asks for a new
  /// one instead of reopening it. A new code clears it.
  final bool ended;

  /// The same step with the given changes; [error] and [codeRejected] are
  /// cleared unless given, as every change answers a new action; [ended]
  /// stays unless given.
  EmailCodeState next({
    String? email,
    DateTime? resendAt,
    bool busy = false,
    String? error,
    bool codeRejected = false,
    int? codeResets,
    bool? ended,
  }) => EmailCodeState(
    email: email ?? this.email,
    resendAt: resendAt ?? this.resendAt,
    busy: busy,
    error: error,
    codeRejected: codeRejected,
    codeResets: codeResets ?? this.codeResets,
    ended: ended ?? this.ended,
  );

  /// After a new code was e-mailed to [email] at [now], to be asked for
  /// again after [resendAfter]: the boxes empty, the countdown restarts.
  EmailCodeState newCode({required String email, required DateTime now, required Duration resendAfter}) =>
      next(email: email, resendAt: now.add(resendAfter), codeResets: codeResets + 1, ended: false);

  /// How long until a new code may be asked for at [now]; zero when it may.
  Duration resendWait(DateTime now) => timeLeft(resendAt, now);

  /// Whether going back to the step for [email] at [now] may reopen it
  /// with this code: the same address, its code still usable, and a new one
  /// could not be asked for yet anyway.
  bool reusableFor(String email, DateTime now) =>
      !ended && this.email == email.trim().toLowerCase() && resendWait(now) > Duration.zero;

  static final _sixDigits = RegExp(r'^\d{6}$');

  /// Whether [code] is six digits, as the server takes it.
  static bool wellFormed(String code) => _sixDigits.hasMatch(code);

  static String get incompleteCode => AppStrings.current.codeIncomplete;

  /// After asking for a code failed with [f] at [now]: a limit on codes
  /// says how long to wait and sets the countdown; anything else (no
  /// network, the server down) is said as it is, and the user tries again.
  EmailCodeState afterSendFailure(ApiFailure f, DateTime now) {
    _log('e-mail code not sent', f);
    final wait = f.rateLimitWait;
    if (wait != null) return next(resendAt: now.add(wait), error: tooManyTriesText(wait));
    return next(error: authFailureMessage(f));
  }

  /// After the server refused the typed code (or the action with it) with
  /// [f]: a wrong code marks the boxes with the server's words (they count
  /// the tries left); an expired one empties them and says to ask again; a
  /// limit on wrong codes says how long to wait; a malformed code (the
  /// request's [field]) marks the boxes; anything else is said as it is.
  /// [expiredText] replaces the usual words for an ended code.
  EmailCodeState afterCheckFailure(ApiFailure f, {String field = 'code', String? expiredText}) {
    _log('e-mail code not accepted', f);
    switch (_codeOf(f)) {
      case ApiErrorCode.emailCodeInvalid:
        return next(codeRejected: true, error: f.serverText ?? f.userMessage);
      case ApiErrorCode.emailCodeExpired:
        return next(codeResets: codeResets + 1, error: expiredText ?? f.userMessage, ended: true);
      case ApiErrorCode.rateLimited:
        return next(error: f.tooManyTriesMessage ?? f.userMessage);
      case ApiErrorCode.validationError || ApiErrorCode.badRequest:
        if (f case ApiHttpFailure(:final fieldErrors) when fieldErrors.any((e) => e.path == field)) {
          return next(codeRejected: true, error: fieldErrors.firstWhere((e) => e.path == field).message);
        }
        return next(error: authFailureMessage(f));
      default:
        return next(error: authFailureMessage(f));
    }
  }

  /// The text for a failed ask for a code on the form (registration, the
  /// address of the reset): a limit says how long to wait.
  static String requestFailureText(ApiFailure f) => f.tooManyTriesMessage ?? authFailureMessage(f);

  static ApiErrorCode? _codeOf(ApiFailure f) => f is ApiHttpFailure ? f.code : null;

  static void _log(String what, ApiFailure f) =>
      AppLog.info('$what: ${f.runtimeType}${f is ApiHttpFailure ? ' ${f.code.wire}' : ''}');
}
