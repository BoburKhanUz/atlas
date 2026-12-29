import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_policy/app_policy.dart';
import '../../../core/app_policy/providers.dart';
import '../../../core/legal/ai_consents.dart';
import '../../../core/legal/legal_version.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/user_messages.dart';
import '../../../core/profile/age_pause.dart';
import '../../../core/profile/birth_date_rules.dart';
import '../../../core/profile/providers.dart';
import '../../../core/session/providers.dart';
import '../../../core/session/session_controller.dart' show SignInRefused;
import '../providers.dart';
import 'auth_messages.dart';
import 'email_code_state.dart';

@immutable
class RegisterState {
  const RegisterState({
    this.loadingLegal = false,
    this.requestingCode = false,
    this.error,
    this.consentResets = 0,
    this.code,
    this.backToForm = 0,
  });

  /// The legal documents are being loaded before the registration is sent.
  final bool loadingLegal;

  /// The e-mail code is being asked for (the owner's switch is on).
  final bool requestingCode;

  /// Why the last registration (or the ask for its code) failed, shown on
  /// the form; null before one or while one runs.
  final String? error;

  /// Goes up each time the documents changed after the user accepted them:
  /// the screen then unticks the consent box, so they are accepted again.
  final int consentResets;

  /// The code step, once a code was e-mailed (B9); null before.
  final EmailCodeState? code;

  /// Goes up when the code step gives way to the form (the documents
  /// changed after they were accepted): the code screen closes.
  final int backToForm;

  RegisterState _with({
    bool loadingLegal = false,
    bool requestingCode = false,
    String? error,
    int? consentResets,
    EmailCodeState? code,
    int? backToForm,
  }) => RegisterState(
    loadingLegal: loadingLegal,
    requestingCode: requestingCode,
    error: error,
    consentResets: consentResets ?? this.consentResets,
    code: code ?? this.code,
    backToForm: backToForm ?? this.backToForm,
  );
}

/// What [RegisterController.submit] did.
enum RegisterSubmit {
  /// The birth date is of someone under 18 and not confirmed yet: nothing
  /// was sent. The screen asks whether the date is right, without saying why,
  /// and submits again with it confirmed.
  confirmAge,

  /// The confirmed birth date is of someone under 18, or one was confirmed on
  /// this phone within [AgePause.length]: nothing was sent, and the screen
  /// says who Lookly is for.
  tooYoung,

  /// The registration was sent: the session signs in, or the refusal is in
  /// [RegisterState.error].
  sent,

  /// The owner's e-mail code is on and a code is on its way to the address
  /// (or one sent to it moments ago still counts down): the code screen
  /// opens.
  codeSent,

  /// Old enough, but nothing was sent: the screen closed while the documents
  /// were loading, they could not be loaded or the code could not be asked
  /// for ([RegisterState.error] says why), or a sign-in was already running.
  notSent,
}

/// What the form held when it was sent: registration sends it again with
/// the code. Kept here, never in the state the screens read.
class _Form {
  const _Form({
    required this.email,
    required this.password,
    required this.birthDate,
    required this.legalVersion,
    required this.consents,
  });
  final String email;
  final String password;
  final DateTime birthDate;
  final String legalVersion;
  final Set<ConsentPurpose> consents;
}

class RegisterController extends Notifier<RegisterState> {
  _Form? _form;

  /// A [submit] runs (the documents, the code, the registration, a check of
  /// the switches): a second tap meanwhile sends nothing.
  bool _submitting = false;

  /// The code screen is open: [submit] answered [RegisterSubmit.codeSent]
  /// and the user has not come back to the form ([changeEmail]) since. A
  /// second quick tap must not open it again.
  bool _codeOpen = false;

  @override
  RegisterState build() => const RegisterState();

  DateTime _now() => ref.read(emailCodeClockProvider)();

  /// Whether [birthDate] is of someone under 18 today in Tashkent (the
  /// server refuses it; nothing is sent).
  bool _tooYoung(DateTime birthDate) => !oldEnough(birthDate, tashkentToday(ref.read(birthDateClockProvider)()));

  /// Registers with the version of the documents behind the screen's links
  /// and the optional AI [consents] ticked, unless [birthDate] is of someone
  /// under 18: that date is asked about once ([RegisterSubmit.confirmAge]),
  /// and confirmed ([ageConfirmed]) it starts the phone's pause. While the owner's e-mail
  /// code is on (`features.emailVerification`), a code is asked for
  /// instead and [RegisterSubmit.codeSent] opens the code screen, whose
  /// [verify] registers. [onGoingAhead] runs once the registration goes
  /// ahead, before anything is loaded or sent. The router leaves the screen
  /// when the session becomes authenticated; a failure of any kind becomes
  /// [RegisterState.error]. While one runs, or while the code screen is
  /// open, another sends nothing ([RegisterSubmit.notSent]).
  Future<RegisterSubmit> submit({
    required String email,
    required String password,
    required DateTime birthDate,
    bool ageConfirmed = false,
    Set<ConsentPurpose> consents = const {},
    VoidCallback? onGoingAhead,
  }) async {
    if (_submitting || _codeOpen) return RegisterSubmit.notSent;
    _submitting = true;
    try {
      final pause = ref.read(agePauseProvider.notifier);
      if (await pause.active()) return RegisterSubmit.tooYoung;
      if (!ref.mounted) return RegisterSubmit.notSent;
      if (_tooYoung(birthDate)) {
        if (!ageConfirmed) return RegisterSubmit.confirmAge;
        await pause.begin();
        return RegisterSubmit.tooYoung;
      }
      final outcome = await _submit(
        email: email,
        password: password,
        birthDate: birthDate,
        consents: consents,
        onGoingAhead: onGoingAhead,
      );
      if (outcome == RegisterSubmit.codeSent) _codeOpen = true;
      return outcome;
    } finally {
      _submitting = false;
    }
  }

  Future<RegisterSubmit> _submit({
    required String email,
    required String password,
    required DateTime birthDate,
    required Set<ConsentPurpose> consents,
    VoidCallback? onGoingAhead,
  }) async {
    onGoingAhead?.call();
    state = state._with(loadingLegal: true);
    final String legalVersion;
    try {
      legalVersion = await currentLegalVersion(ref);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (ref.mounted) state = state._with(error: authFailureMessage(f));
      return RegisterSubmit.notSent;
    }
    if (!ref.mounted) return RegisterSubmit.notSent;
    state = state._with();
    final form = _form = _Form(
      email: email.trim(),
      password: password,
      birthDate: birthDate,
      legalVersion: legalVersion,
      consents: consents,
    );
    if (ref.read(featureSwitchesProvider).emailVerification) {
      // Null: the switch turned out to be off; registration goes ahead without.
      if (await _askCode(form) case final outcome?) return outcome;
      if (!ref.mounted) return RegisterSubmit.notSent;
    }
    return _register(form, recoverMissingCode: true);
  }

  /// Asks for a code to [form]'s address. Null when the server says the
  /// e-mail code is off (FEATURE_DISABLED): the app learns it and the
  /// registration goes ahead without one.
  Future<RegisterSubmit?> _askCode(_Form form) async {
    final current = state.code;
    final now = _now();
    // The same address while its code still counts down (back through
    // "Emailni o‘zgartirish" without changing it): that code is valid and a
    // new ask would only be refused, so the code screen opens again. A code
    // the server ended (expired, five wrong tries) is never reopened.
    if (current != null && current.reusableFor(form.email, now)) {
      state = state._with(code: current.next());
      return RegisterSubmit.codeSent;
    }
    state = state._with(requestingCode: true);
    try {
      final sent = await ref.read(emailCodeRepositoryProvider).requestRegisterCode(form.email);
      if (!ref.mounted) return RegisterSubmit.notSent;
      state = state._with(
        code: EmailCodeState(
          email: sent.email,
          resendAt: now.add(sent.resendAfter),
          codeResets: (current?.codeResets ?? 0) + 1,
        ),
      );
      return RegisterSubmit.codeSent;
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('registration code not sent: ${f.runtimeType}${f is ApiHttpFailure ? ' ${f.code.wire}' : ''}');
      if (!ref.mounted) return RegisterSubmit.notSent;
      if (f case ApiHttpFailure(code: ApiErrorCode.featureDisabled)) {
        ref.read(featureSwitchesProvider.notifier).switchedOff(AppFeature.emailVerification);
        state = state._with();
        return null;
      }
      // An address with an account is CONFLICT, as registration answers it.
      state = state._with(error: EmailCodeState.requestFailureText(f));
      return RegisterSubmit.notSent;
    }
  }

  /// Sends the registration; with [code] from the code screen. A server
  /// that asks for a code the app did not know of ([recoverMissingCode]:
  /// the owner switched it on after the app last checked) is asked again,
  /// and with the switch on now a code is asked for.
  Future<RegisterSubmit> _register(_Form form, {String? code, bool recoverMissingCode = false}) async {
    try {
      await ref
          .read(sessionControllerProvider)
          .register(
            email: form.email,
            password: form.password,
            acceptedLegalVersion: form.legalVersion,
            birthDate: form.birthDate,
            aiProcessingConsent: form.consents.contains(ConsentPurpose.aiProcessing),
            crossBorderConsent: form.consents.contains(ConsentPurpose.crossBorder),
            emailCode: code,
          );
      _settleCodeStep();
    } on SignInRefused {
      // A sign-in is already running: nothing was sent.
      _settleCodeStep();
      return RegisterSubmit.notSent;
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted) return RegisterSubmit.sent;
      final step = state.code;
      if (code != null && step != null) {
        if (legalTextsChanged(f)) {
          // The documents changed after they were accepted: back to the
          // form, where the box is unticked and the new texts accepted.
          _backToForm(f, step);
        } else {
          state = state._with(code: step.afterCheckFailure(f, field: 'emailCode'));
        }
        return RegisterSubmit.sent;
      }
      if (step != null && step.busy) {
        // Registered without a code from the code screen (the owner switched
        // the code off meanwhile) and refused: the code no longer matters,
        // so the form says why, where it can be corrected.
        _backToForm(f, step);
        return RegisterSubmit.sent;
      }
      if (recoverMissingCode && _asksForCode(f)) return _recoverMissingCode(form);
      state = state._with(error: authFailureMessage(f), consentResets: consentResetsAfter(ref, f, state.consentResets));
    }
    return RegisterSubmit.sent;
  }

  /// The code step gives way to the form, which shows why [f] refused the
  /// registration (and unticks the box when the documents changed).
  void _backToForm(ApiFailure f, EmailCodeState step) {
    _codeOpen = false;
    state = state._with(
      error: authFailureMessage(f),
      consentResets: consentResetsAfter(ref, f, state.consentResets),
      code: step.next(),
      backToForm: state.backToForm + 1,
    );
  }

  /// The server wants a code the app did not know of. The switches are
  /// read again (the form shows busy meanwhile); with the code on now, one
  /// is asked for. Otherwise, or if no code could be asked for, the form
  /// says something went wrong: it has no code field to fill in.
  Future<RegisterSubmit> _recoverMissingCode(_Form form) async {
    state = state._with(requestingCode: true);
    if (await _emailCodeOnNow()) {
      if (!ref.mounted) return RegisterSubmit.notSent;
      final outcome = await _askCode(form);
      if (outcome != null) return outcome;
    }
    if (!ref.mounted) return RegisterSubmit.notSent;
    AppLog.info('registration wants an e-mail code the switches do not show');
    state = state._with(error: UserMessages.generic);
    return RegisterSubmit.notSent;
  }

  /// The code step's request ended without anything to say.
  void _settleCodeStep() {
    if (!ref.mounted) return;
    if (state.code case final step? when step.busy) state = state._with(code: step.next());
  }

  static bool _asksForCode(ApiFailure f) => f is ApiHttpFailure && f.fieldErrors.any((e) => e.path == 'emailCode');

  /// Asks the server for its switches again (the answer updates them);
  /// whether the e-mail code is on now. A failed check counts as off.
  Future<bool> _emailCodeOnNow() async {
    try {
      await ref.read(appPolicyRepositoryProvider).get();
    } catch (error) {
      AppLog.info('feature switches not checked (${error.runtimeType})');
      return false;
    }
    return ref.mounted && ref.read(featureSwitchesProvider).emailVerification;
  }

  /// "Tasdiqlash" on the code screen: registers with the six digits.
  Future<void> verify(String code) async {
    final step = state.code;
    final form = _form;
    if (step == null || form == null || step.busy) return;
    if (!EmailCodeState.wellFormed(code)) {
      state = state._with(code: step.next(error: EmailCodeState.incompleteCode));
      return;
    }
    state = state._with(code: step.next(busy: true));
    await _register(form, code: code);
  }

  /// "Kodni qayta yuborish", once the countdown has ended.
  Future<void> resend() async {
    final step = state.code;
    final form = _form;
    final now = _now();
    if (step == null || form == null || step.busy || step.resendWait(now) > Duration.zero) return;
    state = state._with(code: step.next(busy: true));
    try {
      final sent = await ref.read(emailCodeRepositoryProvider).requestRegisterCode(form.email);
      if (!ref.mounted) return;
      state = state._with(
        code: step.newCode(email: sent.email, now: now, resendAfter: sent.resendAfter),
      );
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted) return;
      if (f case ApiHttpFailure(code: ApiErrorCode.featureDisabled)) {
        // The owner switched the code off meanwhile: no code is needed, so
        // the registration the user is finishing goes ahead; refused, the
        // form says why (see [_register]).
        ref.read(featureSwitchesProvider.notifier).switchedOff(AppFeature.emailVerification);
        await _register(form);
        return;
      }
      state = state._with(code: step.afterSendFailure(f, now));
    }
  }

  /// The user typed in the boxes: a "wrong code" mark no longer applies.
  void codeEdited() {
    final step = state.code;
    if (step != null && (step.codeRejected || step.error != null)) state = state._with(code: step.next());
  }

  /// "Emailni o‘zgartirish" (or back): to the form. What was said about the
  /// code does not belong there; its countdown stays for the same address.
  void changeEmail() {
    _codeOpen = false;
    final step = state.code;
    if (step != null && !step.busy && (step.codeRejected || step.error != null)) {
      state = state._with(code: step.next(), error: state.error);
    }
  }
}
