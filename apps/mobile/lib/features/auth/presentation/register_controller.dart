import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/legal/legal_version.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/profile/birth_date_rules.dart';
import '../../../core/profile/providers.dart';
import '../../../core/session/providers.dart';
import '../../../core/session/session_controller.dart' show SignInRefused;
import 'auth_messages.dart';

@immutable
class RegisterState {
  const RegisterState({this.loadingLegal = false, this.error, this.consentResets = 0});

  /// The legal documents are being loaded before the registration is sent.
  final bool loadingLegal;

  /// Why the last registration failed; null before one or while one runs.
  final String? error;

  /// Goes up each time the documents changed after the user accepted them:
  /// the screen then unticks the consent box, so they are accepted again.
  final int consentResets;

  RegisterState copyWith({bool? loadingLegal}) =>
      RegisterState(loadingLegal: loadingLegal ?? this.loadingLegal, error: error, consentResets: consentResets);
}

/// What [RegisterController.submit] did.
enum RegisterSubmit {
  /// The birth date is of someone under 13: nothing was sent (the field says why).
  tooYoung,

  /// The registration was sent: the session signs in, or the refusal is in
  /// [RegisterState.error].
  sent,

  /// Old enough, but nothing was sent: the screen closed while the documents
  /// were loading, they could not be loaded ([RegisterState.error] says
  /// why), or a sign-in was already running.
  notSent,
}

class RegisterController extends Notifier<RegisterState> {
  @override
  RegisterState build() => const RegisterState();

  /// Whether [birthDate] is of someone under 13 today in Tashkent (the
  /// server refuses it; nothing is sent).
  bool _tooYoung(DateTime? birthDate) =>
      birthDate != null && !oldEnough(birthDate, tashkentToday(ref.read(birthDateClockProvider)()));

  /// Registers with the version of the documents behind the screen's links,
  /// unless [birthDate] is of someone under 13. [onGoingAhead] runs once the
  /// registration goes ahead, before anything is loaded or sent. The router
  /// leaves the screen when the session becomes authenticated; a failure of
  /// any kind becomes [RegisterState.error].
  Future<RegisterSubmit> submit({
    required String name,
    required String email,
    required String password,
    DateTime? birthDate,
    VoidCallback? onGoingAhead,
  }) async {
    if (_tooYoung(birthDate)) return RegisterSubmit.tooYoung;
    onGoingAhead?.call();
    state = RegisterState(consentResets: state.consentResets);
    final trimmedName = name.trim();
    var sent = false;
    try {
      state = state.copyWith(loadingLegal: true);
      final String legalVersion;
      try {
        legalVersion = await currentLegalVersion(ref);
      } finally {
        if (ref.mounted) state = state.copyWith(loadingLegal: false);
      }
      if (!ref.mounted) return RegisterSubmit.notSent;
      sent = true;
      await ref
          .read(sessionControllerProvider)
          .register(
            email: email.trim(),
            password: password,
            name: trimmedName.isEmpty ? null : trimmedName,
            acceptedLegalVersion: legalVersion,
            birthDate: birthDate,
          );
    } on SignInRefused {
      // A sign-in is already running: nothing was sent.
      return RegisterSubmit.notSent;
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (ref.mounted) {
        state = RegisterState(
          error: authFailureMessage(f),
          consentResets: consentResetsAfter(ref, f, state.consentResets),
        );
      }
    }
    return sent ? RegisterSubmit.sent : RegisterSubmit.notSent;
  }
}
