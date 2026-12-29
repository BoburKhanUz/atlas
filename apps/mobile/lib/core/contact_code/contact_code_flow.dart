import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_policy/providers.dart';
import '../format/wait_text.dart';
import '../l10n/l10n.dart';
import '../logging/app_log.dart';
import '../network/api_error_code.dart';
import '../network/api_failure.dart';
import '../network/failure_words.dart';
import 'contact_channel.dart';

/// The clock the resend countdown is measured with (tests use a fixed one).
final contactCodeClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// The server's answer to "send a code" (`PhoneCodeResponse`,
/// `EmailCodeResponse`).
@immutable
class ContactCodeSent {
  const ContactCodeSent({required this.contact, required this.resendAfter});

  /// Where the code went, as the server stores it (`+998…`, or the address
  /// in lower case).
  final String contact;

  /// How long until a new code may be asked for.
  final Duration resendAfter;
}

/// Where the user is in the flow: typing the number or the address, typing
/// the code, or done (the code was accepted).
enum ContactCodeStep { enterContact, enterCode, done }

/// What [ContactCodeFlow.request] did, so the first step knows whether to
/// open the code step.
enum CodeRequestOutcome {
  /// The server sent the code, or the one it sent before can still be typed.
  sent,

  /// The code may or may not have left (`SMS_UNAVAILABLE`, or no answer in
  /// time): the code step opens all the same, as a late one is still valid.
  mayArrive,

  /// Nothing was sent: the reason is in [ContactCodeState.error].
  refused,
}

@immutable
class ContactCodeState {
  const ContactCodeState({
    this.step = ContactCodeStep.enterContact,
    this.contact,
    this.resendAt,
    this.busy = false,
    this.error,
    this.note,
    this.sendUncertain = false,
    this.codeRejected = false,
    this.codeEnded = false,
    this.codeResets = 0,
    this.blocked = false,
    this.switchedOff = false,
  });

  final ContactCodeStep step;

  /// The number (`+998…`) or the address a code was asked for; null before
  /// the first ask, and empty while only the server knows it
  /// ([ContactCodeFlow.requestShared]).
  final String? contact;

  /// From when a new code may be asked for; null when it may be at once.
  final DateTime? resendAt;

  /// A request to the server is running.
  final bool busy;

  /// Why the last action failed, in the app's language; null when it did not.
  final String? error;

  /// Information for the user that is no failure (the code may arrive late).
  final String? note;

  /// The last ask for a code ended without knowing whether it left; false
  /// again once a code was sent. The code step then says a code was asked
  /// for, not that one was sent.
  final bool sendUncertain;

  /// The server said the code is wrong: the boxes are marked until the user
  /// types again.
  final bool codeRejected;

  /// The server said this code can no longer be used (it expired, was used,
  /// or took its fifth wrong try): coming back to the code step asks for a
  /// new one instead of reopening it. A new code clears it.
  final bool codeEnded;

  /// Counts the times the typed code must be emptied (it expired, or a new
  /// one was sent): the code screen clears its boxes when this changes.
  final int codeResets;

  /// The account is blocked: [error] is shown with the support contacts.
  final bool blocked;

  /// The server stopped sending these codes while the user was here.
  final bool switchedOff;

  ContactCodeState _with({
    ContactCodeStep? step,
    String? contact,
    DateTime? resendAt,
    bool busy = false,
    String? error,
    String? note,
    bool? sendUncertain,
    bool codeRejected = false,
    bool? codeEnded,
    int? codeResets,
    bool blocked = false,
    bool switchedOff = false,
  }) => ContactCodeState(
    step: step ?? this.step,
    contact: contact ?? this.contact,
    resendAt: resendAt ?? this.resendAt,
    busy: busy,
    error: error,
    note: note,
    sendUncertain: sendUncertain ?? this.sendUncertain,
    codeRejected: codeRejected,
    codeEnded: codeEnded ?? this.codeEnded,
    codeResets: codeResets ?? this.codeResets,
    blocked: blocked,
    switchedOff: switchedOff,
  );
}

/// Asking for a code by SMS or e-mail and checking it, shared by the sign-in
/// and by the profile's "Kirish usullari". A feature supplies its [channel]
/// and its two server calls ([sendCode], [checkCode]); the steps, the
/// countdown and the failures are handled here the same way for all.
abstract class ContactCodeFlow extends Notifier<ContactCodeState> {
  /// When it is not known whether a code left, a new one is offered after the
  /// usual wait: the first may still arrive, and a new one would replace it.
  static const waitAfterUncertainSend = Duration(seconds: 60);

  /// What a code looks like, however it was sent.
  static final sixDigits = RegExp(r'^\d{6}$');

  @override
  ContactCodeState build() => const ContactCodeState();

  /// How the code travels.
  ContactChannel get channel;

  /// Asks the server to send a code to [contact], as
  /// [ContactChannel.normalized] made it. Throws on failure.
  @protected
  Future<ContactCodeSent> sendCode(String contact);

  /// Has the server check [code] for [contact]: true when it was accepted,
  /// false when nothing was sent and nothing changed (the flow then stays
  /// where it is). Throws on failure.
  @protected
  Future<bool> checkCode(String contact, String code);

  /// What the user is told when these codes were switched off while they
  /// were here.
  @protected
  String get switchedOffText;

  /// Whether the feature deals with [failure] of either call itself, leaving
  /// this flow with nothing to say about it.
  @protected
  Future<bool> takes(ApiFailure failure) async => false;

  DateTime _now() => ref.read(contactCodeClockProvider)();

  /// How long until a new code may be asked for; zero when it may be now.
  Duration resendWait() => timeLeft(state.resendAt, _now());

  /// The last code asked for may still be typed: neither used up nor refused
  /// by the server.
  bool get _hasCode => state.step == ContactCodeStep.enterCode && !state.codeEnded;

  /// Sends a code to the number or the address [typed] on the first step.
  Future<CodeRequestOutcome> request(String typed) async {
    if (state.busy) return CodeRequestOutcome.refused;
    final contact = channel.normalized(typed);
    if (contact == null) {
      state = state._with(error: channel.problemWith(typed));
      return CodeRequestOutcome.refused;
    }
    // The same contact while its code still counts down (back from the code
    // step without changing it): that code is valid and a new ask would only
    // be refused, so the code step opens again.
    if (contact == state.contact && _hasCode && resendWait() > Duration.zero) {
      state = state._with(note: state.note);
      return CodeRequestOutcome.sent;
    }
    // Another contact than the one a code was sent to: its countdown does
    // not apply.
    if (contact != state.contact) {
      state = ContactCodeState(contact: contact, codeResets: state.codeResets, busy: true);
    } else {
      state = state._with(busy: true, step: _hasCode ? null : ContactCodeStep.enterContact);
    }
    return _send(contact);
  }

  /// Sends a code to a contact the server knows and the user does not type
  /// (the number shared with the Telegram bot): [sendCode] is given an empty
  /// one until an answer names it. While the last code still counts down the
  /// code step opens again, as in [request].
  @protected
  Future<CodeRequestOutcome> requestShared() async {
    if (state.busy) return CodeRequestOutcome.refused;
    if (_hasCode && resendWait() > Duration.zero) {
      return CodeRequestOutcome.sent;
    }
    state = state._with(busy: true, step: _hasCode ? null : ContactCodeStep.enterContact, contact: state.contact ?? '');
    return _send(state.contact!);
  }

  /// Sends a new code to the same contact, from the code step, once the
  /// countdown has ended.
  Future<void> resend() async {
    final contact = state.contact;
    if (contact == null || state.busy || resendWait() > Duration.zero) return;
    state = state._with(busy: true);
    await _send(contact);
  }

  Future<CodeRequestOutcome> _send(String contact) async {
    try {
      final sent = await sendCode(contact);
      if (!ref.mounted) return CodeRequestOutcome.sent;
      state = state._with(
        step: ContactCodeStep.enterCode,
        contact: sent.contact,
        resendAt: _now().add(sent.resendAfter),
        codeResets: state.codeResets + 1,
        codeEnded: false,
        sendUncertain: false,
      );
      return CodeRequestOutcome.sent;
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('${channel.name} code not sent: ${_described(f)}');
      if (!ref.mounted) return CodeRequestOutcome.refused;
      if (await _taken(f)) return CodeRequestOutcome.refused;
      if (_mayHaveLeft(f) case final note?) {
        state = state._with(
          step: ContactCodeStep.enterCode,
          resendAt: _now().add(waitAfterUncertainSend),
          note: note,
          codeEnded: false,
          sendUncertain: true,
        );
        return CodeRequestOutcome.mayArrive;
      }
      _fail(f);
      // No new code for a while, which may be long: the one sent before is
      // still valid, so the way to its step stays open.
      if (_hasCode && _codeOf(f) == ApiErrorCode.rateLimited) return CodeRequestOutcome.sent;
      return CodeRequestOutcome.refused;
    }
  }

  /// The feature dealt with [f] ([takes]), or the flow is gone.
  Future<bool> _taken(ApiFailure f) async {
    final taken = await takes(f);
    if (!ref.mounted) return true;
    if (taken) state = state._with();
    return taken;
  }

  /// What to tell the user when [f] leaves it unknown whether a code is on
  /// its way: the SMS provider did not say, or the request may have gone out
  /// and its answer was lost. Null when no code was sent.
  static String? _mayHaveLeft(ApiFailure f) => switch (f) {
    ApiHttpFailure(code: ApiErrorCode.smsUnavailable) => AppStrings.current.smsMayArrive,
    ApiFailure(mayHaveArrived: true) => AppStrings.current.codeMayArrive,
    _ => null,
  };

  /// Checks the six digits typed on the code step.
  Future<void> verify(String code) async {
    final contact = state.contact;
    if (contact == null || state.busy) return;
    if (!sixDigits.hasMatch(code)) {
      state = state._with(error: AppStrings.current.codeIncomplete);
      return;
    }
    state = state._with(busy: true);
    try {
      final accepted = await checkCode(contact, code);
      if (!ref.mounted) return;
      state = state._with(step: accepted ? ContactCodeStep.done : null);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('${channel.name} code not accepted: ${_described(f)}');
      if (!ref.mounted || await _taken(f)) return;
      final answer = _codeOf(f);
      if (answer == channel.invalidCode) {
        // The server's message counts the tries left.
        state = state._with(codeRejected: true, error: f.serverText ?? f.userMessage);
      } else if (answer == channel.expiredCode) {
        state = state._with(codeResets: state.codeResets + 1, codeEnded: true, error: f.userMessage);
      } else {
        _fail(f, checking: true);
      }
    }
  }

  /// "Raqamni o‘zgartirish", "Emailni o‘zgartirish": back to the first step.
  /// What was said about the code (a wrong code, its tries left) does not
  /// belong there; a blocked account's notice and a switched-off feature
  /// stay, and so does the late-code note for the same contact.
  void changeContact() {
    if (!ref.mounted || state.blocked || state.switchedOff) return;
    if (state.codeRejected || state.error != null) state = state._with(note: state.note);
  }

  /// The user typed in the boxes: a "wrong code" mark no longer applies. A
  /// blocked account's notice (with the support contacts) and a switched-off
  /// feature stay as they are.
  void codeEdited() {
    if (state.blocked || state.switchedOff) return;
    if (state.codeRejected || state.error != null || state.note != null) state = state._with();
  }

  /// [checking]: the failure answered a code check, not a request for a
  /// code.
  void _fail(ApiFailure f, {bool checking = false}) {
    switch (_codeOf(f)) {
      case ApiErrorCode.featureDisabled:
        ref.read(featureSwitchesProvider.notifier).switchedOff(channel.feature);
        state = state._with(switchedOff: true, error: switchedOffText);
      case ApiErrorCode.accountBlocked:
        state = state._with(blocked: true, error: f.userMessage);
      case ApiErrorCode.rateLimited:
        // A limit on sending codes sets the resend countdown; the limit on
        // wrong codes from this address does not: a new code could not be
        // checked during it either, and the send wait is the server's own.
        final wait = f.rateLimitWait;
        state = state._with(
          resendAt: wait == null || checking ? null : _now().add(wait),
          error: f.tooManyTriesMessage ?? f.userMessage,
        );
      default:
        state = state._with(error: _messageFor(f));
    }
  }

  /// The text for a failure with no rule of its own: a contact the server
  /// refuses names its field's problem (the account's own number, a malformed
  /// address); anything else has its usual text.
  String _messageFor(ApiFailure failure) {
    if (failure case ApiHttpFailure(code: ApiErrorCode.validationError || ApiErrorCode.badRequest, :final fieldErrors)
        when fieldErrors.isNotEmpty) {
      return fieldErrors.firstWhere((e) => e.path == channel.field, orElse: () => fieldErrors.first).message;
    }
    return failure.userMessage;
  }

  static String _described(ApiFailure f) => '${f.runtimeType}${f is ApiHttpFailure ? ' ${f.code.wire}' : ''}';

  static ApiErrorCode? _codeOf(ApiFailure f) => f is ApiHttpFailure ? f.code : null;
}
