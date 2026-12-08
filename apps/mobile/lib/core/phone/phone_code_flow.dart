import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_policy/app_policy.dart';
import '../app_policy/providers.dart';
import '../format/uz_phone.dart';
import '../logging/app_log.dart';
import '../network/api_error_code.dart';
import '../network/api_failure.dart';

/// The clock the resend countdown is measured with (tests use a fixed one).
final phoneCodeClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// The server's answer to "send a code" (`PhoneCodeResponse`).
@immutable
class PhoneCodeSent {
  const PhoneCodeSent({required this.phone, required this.resendAfter});

  /// The number the code went to, as the server stores it (`+998…`).
  final String phone;

  /// How long until a new code may be asked for.
  final Duration resendAfter;
}

/// Where the user is in the flow: typing the number, typing the code, or
/// done (the code was accepted).
enum PhoneCodeStep { enterPhone, enterCode, done }

/// What [PhoneCodeFlow.request] did, so the phone screen knows whether to
/// open the code screen.
enum CodeRequestOutcome {
  /// The server sent the code.
  sent,

  /// The SMS may or may not have left (`SMS_UNAVAILABLE`): the code screen
  /// opens all the same, as a late SMS still carries a valid code.
  mayArrive,

  /// Nothing was sent: the reason is in [PhoneCodeState.error].
  refused,
}

@immutable
class PhoneCodeState {
  const PhoneCodeState({
    this.step = PhoneCodeStep.enterPhone,
    this.phone,
    this.resendAt,
    this.busy = false,
    this.error,
    this.note,
    this.sendUncertain = false,
    this.codeRejected = false,
    this.codeResets = 0,
    this.blocked = false,
    this.switchedOff = false,
  });

  final PhoneCodeStep step;

  /// The number a code was asked for (`+998…`); null before the first ask.
  final String? phone;

  /// From when a new code may be asked for; null when it may be at once.
  final DateTime? resendAt;

  /// A request to the server is running.
  final bool busy;

  /// Why the last action failed, in Uzbek; null when it did not.
  final String? error;

  /// Information for the user that is no failure (the SMS may arrive late).
  final String? note;

  /// The last ask for a code ended without knowing whether the SMS left
  /// (`SMS_UNAVAILABLE`); false again once a code was sent. The code step
  /// then says a code was asked for, not that one was sent.
  final bool sendUncertain;

  /// The server said the code is wrong: the boxes are marked until the user
  /// types again.
  final bool codeRejected;

  /// Counts the times the typed code must be emptied (it expired, or a new
  /// one was sent): the code screen clears its boxes when this changes.
  final int codeResets;

  /// The account is blocked: [error] is shown with the support contacts.
  final bool blocked;

  /// The owner switched SMS sign-in off while the user was here.
  final bool switchedOff;

  PhoneCodeState _with({
    PhoneCodeStep? step,
    String? phone,
    DateTime? resendAt,
    bool busy = false,
    String? error,
    String? note,
    bool? sendUncertain,
    bool codeRejected = false,
    int? codeResets,
    bool blocked = false,
    bool switchedOff = false,
  }) => PhoneCodeState(
    step: step ?? this.step,
    phone: phone ?? this.phone,
    resendAt: resendAt ?? this.resendAt,
    busy: busy,
    error: error,
    note: note,
    sendUncertain: sendUncertain ?? this.sendUncertain,
    codeRejected: codeRejected,
    codeResets: codeResets ?? this.codeResets,
    blocked: blocked,
    switchedOff: switchedOff,
  );
}

/// Asking for an SMS code and checking it (M8), shared by the sign-in and
/// the linking of a number in the profile. A feature supplies its two
/// server calls ([sendCode], [checkCode]); the steps, the countdown and the
/// failures are handled here the same way for both.
abstract class PhoneCodeFlow extends Notifier<PhoneCodeState> {
  /// After `SMS_UNAVAILABLE` a new code is offered after the usual wait: the
  /// SMS may still arrive, and a new code would replace the one it carries.
  static const waitAfterUnsentSms = Duration(seconds: 60);

  static const incompletePhone = 'Telefon raqamini to‘liq kiriting: 9 ta raqam.';
  static const incompleteCode = 'Kod 6 ta raqamdan iborat bo‘lishi kerak.';
  static const smsMayArrive =
      'SMS yuborishda muammo bo‘ldi. Kod kelsa, uni kiriting; kelmasa, birozdan so‘ng qayta so‘rang.';
  static const switchedOffMessage = 'Telefon raqam bilan kirish hozir ishlamayapti.';

  static final _sixDigits = RegExp(r'^\d{6}$');

  @override
  PhoneCodeState build() => const PhoneCodeState();

  /// Asks the server to send a code to [phone] (`+998…`). Throws on failure.
  @protected
  Future<PhoneCodeSent> sendCode(String phone);

  /// Has the server check [code] for [phone]: true when it was accepted,
  /// false when nothing was sent and nothing changed (the flow then stays
  /// where it is). Throws on failure.
  @protected
  Future<bool> checkCode(String phone, String code);

  /// What the user is told when the owner switched the feature off while
  /// they were here.
  @protected
  String get switchedOffText => switchedOffMessage;

  /// The text for a failure the flow does not handle itself: a number the
  /// server refuses names the `phone` field's problem (the account's own
  /// number, a malformed one); anything else has its usual text.
  @protected
  String messageFor(ApiFailure failure) {
    if (failure case ApiHttpFailure(code: ApiErrorCode.validationError || ApiErrorCode.badRequest, :final fieldErrors)
        when fieldErrors.isNotEmpty) {
      return fieldErrors.firstWhere((e) => e.path == 'phone', orElse: () => fieldErrors.first).message;
    }
    return failure.userMessage;
  }

  DateTime _now() => ref.read(phoneCodeClockProvider)();

  /// How long until a new code may be asked for; zero when it may be now.
  Duration resendWait() {
    final at = state.resendAt;
    if (at == null) return Duration.zero;
    final left = at.difference(_now());
    return left.isNegative ? Duration.zero : left;
  }

  /// Sends a code to the number [typed] on the phone screen.
  Future<CodeRequestOutcome> request(String typed) async {
    if (state.busy) return CodeRequestOutcome.refused;
    final phone = uzPhoneE164(typed);
    if (phone == null) {
      state = state._with(error: incompletePhone);
      return CodeRequestOutcome.refused;
    }
    // The same number while its code still counts down (back through
    // "Raqamni o‘zgartirish" without changing it): that code is valid and a
    // new ask would only be refused, so the code step opens again.
    if (phone == state.phone && state.step == PhoneCodeStep.enterCode && resendWait() > Duration.zero) {
      state = state._with(note: state.note);
      return CodeRequestOutcome.sent;
    }
    // Another number than the one a code was sent to: its countdown does
    // not apply.
    if (phone != state.phone) {
      state = PhoneCodeState(phone: phone, codeResets: state.codeResets, busy: true);
    } else {
      state = state._with(busy: true, step: PhoneCodeStep.enterPhone);
    }
    return _send(phone);
  }

  /// Sends a new code to the same number, from the code screen, once the
  /// countdown has ended.
  Future<void> resend() async {
    final phone = state.phone;
    if (phone == null || state.busy || resendWait() > Duration.zero) return;
    state = state._with(busy: true);
    await _send(phone);
  }

  Future<CodeRequestOutcome> _send(String phone) async {
    try {
      final sent = await sendCode(phone);
      if (!ref.mounted) return CodeRequestOutcome.sent;
      state = state._with(
        step: PhoneCodeStep.enterCode,
        phone: sent.phone,
        resendAt: _now().add(sent.resendAfter),
        codeResets: state.codeResets + 1,
        sendUncertain: false,
      );
      return CodeRequestOutcome.sent;
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('phone code not sent: ${f.runtimeType}${f is ApiHttpFailure ? ' ${f.code.wire}' : ''}');
      if (!ref.mounted) return CodeRequestOutcome.refused;
      if (_codeOf(f) == ApiErrorCode.smsUnavailable) {
        state = state._with(
          step: PhoneCodeStep.enterCode,
          resendAt: _now().add(waitAfterUnsentSms),
          note: smsMayArrive,
          sendUncertain: true,
        );
        return CodeRequestOutcome.mayArrive;
      }
      _fail(f);
      return CodeRequestOutcome.refused;
    }
  }

  /// Checks the six digits typed on the code screen.
  Future<void> verify(String code) async {
    final phone = state.phone;
    if (phone == null || state.busy) return;
    if (!_sixDigits.hasMatch(code)) {
      state = state._with(error: incompleteCode);
      return;
    }
    state = state._with(busy: true);
    try {
      final accepted = await checkCode(phone, code);
      if (!ref.mounted) return;
      state = state._with(step: accepted ? PhoneCodeStep.done : null);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('phone code not accepted: ${f.runtimeType}${f is ApiHttpFailure ? ' ${f.code.wire}' : ''}');
      if (!ref.mounted) return;
      switch (_codeOf(f)) {
        case ApiErrorCode.phoneCodeInvalid:
          // The server's message counts the tries left.
          state = state._with(codeRejected: true, error: _serverText(f) ?? f.userMessage);
        case ApiErrorCode.phoneCodeExpired:
          state = state._with(codeResets: state.codeResets + 1, error: f.userMessage);
        default:
          _fail(f, checking: true);
      }
    }
  }

  /// "Raqamni o‘zgartirish": back to the phone step. What was said about the
  /// code (a wrong code, its tries left) does not belong there; a blocked
  /// account's notice and a switched-off feature stay, and so does the
  /// late-SMS note for the same number.
  void changeNumber() {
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
        ref.read(featureSwitchesProvider.notifier).switchedOff(AppFeature.smsSignIn);
        state = state._with(switchedOff: true, error: switchedOffText);
      case ApiErrorCode.accountBlocked:
        state = state._with(blocked: true, error: f.userMessage);
      case ApiErrorCode.rateLimited:
        // A limit on sending codes sets the resend countdown; the limit on
        // wrong codes from this address does not: a new code could not be
        // checked during it either, and the send wait is the server's own.
        final wait = f.retryAfter;
        state = state._with(
          resendAt: wait == null || checking ? null : _now().add(wait),
          error: wait == null ? f.userMessage : 'Juda ko‘p urinish. ${waitText(wait)}dan so‘ng qayta urinib ko‘ring.',
        );
      default:
        state = state._with(error: messageFor(f));
    }
  }

  static ApiErrorCode? _codeOf(ApiFailure f) => f is ApiHttpFailure ? f.code : null;

  static String? _serverText(ApiFailure f) {
    final text = f is ApiHttpFailure ? f.serverMessage?.trim() : null;
    return text == null || text.isEmpty || text.length > 200 ? null : text;
  }

  /// A wait as people say it: "45 soniya", "3 daqiqa", "2 soat" (rounded
  /// up, so the user never comes back too early).
  static String waitText(Duration wait) {
    final seconds = wait.inSeconds + (wait.inMicroseconds % Duration.microsecondsPerSecond == 0 ? 0 : 1);
    if (seconds < 60) return '${seconds < 1 ? 1 : seconds} soniya';
    final minutes = (seconds + 59) ~/ 60;
    if (minutes < 60) return '$minutes daqiqa';
    return '${(minutes + 59) ~/ 60} soat';
  }
}
