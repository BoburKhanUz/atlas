import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/legal/legal_repository.dart' show LegalBundle;
import '../../../core/legal/providers.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/session/providers.dart';
import '../../../core/session/session_controller.dart' show SignInRefused;
import '../domain/birth_date_rules.dart';
import '../providers.dart';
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

  /// Old enough: the registration went ahead (its failure, if any, is in
  /// the state; nothing was sent if the screen closed while the documents
  /// were loading).
  sent,
}

class RegisterController extends Notifier<RegisterState> {
  @override
  RegisterState build() => const RegisterState();

  /// Whether [birthDate] is of someone under 13 today in Tashkent (the
  /// server refuses it; nothing is sent).
  bool tooYoung(DateTime? birthDate) =>
      birthDate != null && !oldEnough(birthDate, tashkentToday(ref.read(birthDateClockProvider)()));

  /// Registers with the version of the documents behind the screen's links.
  /// The router leaves the screen when the session becomes authenticated; a
  /// failure of any kind becomes [RegisterState.error].
  Future<RegisterSubmit> submit({
    required String name,
    required String email,
    required String password,
    DateTime? birthDate,
  }) async {
    if (tooYoung(birthDate)) return RegisterSubmit.tooYoung;
    state = RegisterState(consentResets: state.consentResets);
    final trimmedName = name.trim();
    try {
      if (ref.read(legalDocumentsProvider).hasError) ref.invalidate(legalDocumentsProvider);
      state = state.copyWith(loadingLegal: true);
      final LegalBundle legal;
      try {
        legal = await ref.read(legalDocumentsProvider.future);
      } finally {
        if (ref.mounted) state = state.copyWith(loadingLegal: false);
      }
      if (!ref.mounted) return RegisterSubmit.sent;
      await ref
          .read(sessionControllerProvider)
          .register(
            email: email.trim(),
            password: password,
            name: trimmedName.isEmpty ? null : trimmedName,
            acceptedLegalVersion: legal.version,
            birthDate: birthDate,
          );
    } on SignInRefused {
      // A sign-in is already running.
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted) return RegisterSubmit.sent;
      var resets = state.consentResets;
      if (f is ApiHttpFailure && f.fieldErrors.any((e) => e.path == 'acceptedLegalVersion')) {
        // The documents changed since they were loaded: load the new ones and ask again.
        ref.invalidate(legalDocumentsProvider);
        resets++;
      }
      state = RegisterState(error: authFailureMessage(f), consentResets: resets);
    }
    return RegisterSubmit.sent;
  }
}
