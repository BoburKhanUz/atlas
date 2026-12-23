import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/session/providers.dart';
import '../providers.dart';
import 'email_code_state.dart';

@immutable
class ForgotPasswordState {
  const ForgotPasswordState({this.busy = false, this.error, this.code, this.passwordError, this.done = false});

  /// The code is being asked for (the address screen).
  final bool busy;

  /// Why asking for the code failed, on the address screen.
  final String? error;

  /// The code step, once a code was asked for; null before. The answer
  /// never says whether the address has an account.
  final EmailCodeState? code;

  /// The server's refusal of the new password, under its field.
  final String? passwordError;

  /// The new password is set: the user signs in with it.
  final bool done;

  ForgotPasswordState _with({bool busy = false, String? error, EmailCodeState? code, String? passwordError}) =>
      ForgotPasswordState(busy: busy, error: error, code: code ?? this.code, passwordError: passwordError);
}

/// The password reset by an e-mailed code (B9): the address, then the code
/// with the new password. The e-mailed link of earlier versions stays on the
/// server for the website and older apps; this app no longer asks for it.
class ForgotPasswordController extends Notifier<ForgotPasswordState> {
  /// The code screen is open: [requestCode] answered true and the user has
  /// not come back to the address ([leaveCode]) since. A second quick tap
  /// must not open it again.
  bool _codeOpen = false;

  /// The reset is for the signed-in account's own address (from the
  /// profile): its success ends this session, whatever the address reads.
  bool _ownAccount = false;

  @override
  ForgotPasswordState build() => const ForgotPasswordState();

  DateTime _now() => ref.read(emailCodeClockProvider)();

  /// The words for an ended code on the reset: the server answers the same
  /// for an address without an account, so the address is worth a look.
  static String get codeEndedText => AppStrings.current.resetCodeExpired;

  /// Asks for a code to [email]; true when the code screen opens. A failure
  /// of any kind becomes [ForgotPasswordState.error]. [ownAccount]: the
  /// signed-in account's own address, from the profile.
  Future<bool> requestCode(String email, {bool ownAccount = false}) async {
    if (state.busy || _codeOpen) return false;
    _ownAccount = ownAccount;
    final address = email.trim();
    final current = state.code;
    final now = _now();
    // The same address while its code still counts down (back from the
    // code screen without changing it): that code is valid and a new ask
    // would only be refused, so the code screen opens again. A code the
    // server ended (expired, five wrong tries) is never reopened.
    if (current != null && current.reusableFor(address, now)) {
      state = state._with(code: current.next());
      _codeOpen = true;
      return true;
    }
    state = state._with(busy: true);
    try {
      final sent = await ref.read(emailCodeRepositoryProvider).requestPasswordResetCode(address);
      if (!ref.mounted) return false;
      state = state._with(
        code: EmailCodeState(
          email: sent.email,
          resendAt: now.add(sent.resendAfter),
          codeResets: (current?.codeResets ?? 0) + 1,
        ),
      );
      _codeOpen = true;
      return true;
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('reset code not sent: ${f.runtimeType}${f is ApiHttpFailure ? ' ${f.code.wire}' : ''}');
      if (!ref.mounted) return false;
      state = state._with(error: EmailCodeState.requestFailureText(f));
      return false;
    }
  }

  /// "Kodni qayta yuborish", once the countdown has ended.
  Future<void> resend() async {
    final step = state.code;
    final now = _now();
    if (step == null || step.busy || step.resendWait(now) > Duration.zero) return;
    state = state._with(code: step.next(busy: true));
    try {
      final sent = await ref.read(emailCodeRepositoryProvider).requestPasswordResetCode(step.email);
      if (!ref.mounted) return;
      state = state._with(
        code: step.newCode(email: sent.email, now: now, resendAfter: sent.resendAfter),
      );
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (ref.mounted) state = state._with(code: step.afterSendFailure(f, now));
    }
  }

  /// "Parolni saqlash": sets [password] with the six digits of [code]. The
  /// server then signs out every session of the account; this one too when
  /// it is the account's (the session ends here as well). Every failure,
  /// from the server or here, ends the step's request.
  Future<void> reset({required String code, required String password}) async {
    final step = state.code;
    if (step == null || step.busy || state.done) return;
    if (!EmailCodeState.wellFormed(code)) {
      state = state._with(code: step.next(error: EmailCodeState.incompleteCode));
      return;
    }
    state = state._with(code: step.next(busy: true));
    try {
      await ref.read(emailCodeRepositoryProvider).resetPassword(email: step.email, code: code, password: password);
      // Signed out everywhere: the sign-in screen says so.
      await ref.read(sessionControllerProvider).passwordWasReset(email: step.email, ownAccount: _ownAccount);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted) return;
      if (f case ApiHttpFailure(code: ApiErrorCode.validationError || ApiErrorCode.badRequest, :final fieldErrors)
          when fieldErrors.any((e) => e.path == 'password')) {
        AppLog.info('new password refused: ${f.code.wire}');
        state = state._with(
          code: step.next(),
          passwordError: fieldErrors.firstWhere((e) => e.path == 'password').message,
        );
        return;
      }
      state = state._with(code: step.afterCheckFailure(f, expiredText: codeEndedText));
      return;
    }
    if (ref.mounted) state = ForgotPasswordState(code: step.next(), done: true);
  }

  /// The user typed in the boxes: a "wrong code" mark no longer applies.
  void codeEdited() {
    final step = state.code;
    if (step != null && (step.codeRejected || step.error != null)) {
      state = state._with(code: step.next(), passwordError: state.passwordError);
    }
  }

  /// The user typed a new password: the server's refusal of the old one no
  /// longer applies.
  void passwordEdited() {
    if (state.passwordError != null) state = state._with();
  }

  /// Back to the address: what was said about the code does not belong
  /// there; its countdown stays for the same address.
  void leaveCode() {
    _codeOpen = false;
    final step = state.code;
    if (step != null && !step.busy && (step.codeRejected || step.error != null || state.passwordError != null)) {
      state = state._with(code: step.next());
    }
  }
}
