import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/legal/legal_version.dart';
import '../../../core/legal/providers.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/profile/age_pause.dart';
import '../../../core/profile/birth_date_rules.dart';
import '../../../core/profile/providers.dart';
import '../../../core/session/providers.dart' show userDataReloadsProvider;

@immutable
class ConsentState {
  const ConsentState({this.busy = false, this.error, this.consentResets = 0});

  /// The consent is being sent (or the texts loaded first).
  final bool busy;

  /// Why the last attempt failed; null before one or while one runs.
  final String? error;

  /// Goes up each time the texts changed again after they were loaded: the
  /// screen then unticks the consent box, so the new ones are accepted.
  final int consentResets;
}

/// What [ConsentController.accept] did.
enum ConsentOutcome {
  /// Sent: the app opens, or [ConsentState.error] says why not.
  done,

  /// The birth date is of someone under 18 and not confirmed yet: nothing was
  /// sent; the screen asks whether the date is right.
  confirmAge,

  /// It was confirmed, now or on this phone within a day: nothing was sent.
  tooYoung,
}

/// Accepts the current privacy policy and terms of use
/// (POST /api/v1/legal/consent) with the version of the texts behind the
/// screen's links and the birth date of an account that has none, then lets
/// the user into the app.
class ConsentController extends Notifier<ConsentState> {
  @override
  ConsentState build() => const ConsentState();

  /// Ignored while an attempt runs (double tap). A failure of any kind
  /// becomes [ConsentState.error].
  Future<ConsentOutcome> accept({DateTime? birthDate, bool ageConfirmed = false}) async {
    if (state.busy) return ConsentOutcome.done;
    state = ConsentState(busy: true, consentResets: state.consentResets);
    if (birthDate != null) {
      final refused = await _refuse(birthDate, ageConfirmed: ageConfirmed);
      if (!ref.mounted) return ConsentOutcome.done;
      if (refused != null) {
        state = ConsentState(consentResets: state.consentResets);
        return refused;
      }
    }
    // Read now: once the texts are loaded the consent is sent, as it always
    // was, even if the screen closed meanwhile.
    final legalRepository = ref.read(legalRepositoryProvider);
    try {
      await legalRepository.accept(version: await currentLegalVersion(ref), birthDate: birthDate);
      if (!ref.mounted) return ConsentOutcome.done;
      // Whatever was asked for before the acceptance was refused: read again.
      // The AI consents too: they ended with the old texts, so the next AI
      // function asks for them.
      ref.read(userDataReloadsProvider.notifier).reload();
      ref.read(consentGateProvider).markAccepted();
      if (ref.mounted) state = ConsentState(consentResets: state.consentResets);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('consent not accepted: ${f.describe()}');
      if (!ref.mounted) return ConsentOutcome.done;
      // Refused for the birth date: the app may not have known it is missing.
      if (f is ApiHttpFailure && f.fieldErrors.any((e) => e.path == 'birthDate')) {
        unawaited(ref.read(consentGateProvider).recheckAge());
      }
      state = ConsentState(
        error: f is ApiHttpFailure && f.fieldErrors.isNotEmpty ? f.fieldErrors.first.message : f.userMessage,
        consentResets: consentResetsAfter(ref, f, state.consentResets),
      );
    }
    return ConsentOutcome.done;
  }

  /// Why [birthDate] is not sent, or null when it is an adult's and the
  /// phone's pause does not run.
  Future<ConsentOutcome?> _refuse(DateTime birthDate, {required bool ageConfirmed}) async {
    final pause = ref.read(agePauseProvider.notifier);
    final today = tashkentToday(ref.read(birthDateClockProvider)());
    if (await pause.active()) return ConsentOutcome.tooYoung;
    if (oldEnough(birthDate, today)) return null;
    if (!ageConfirmed) return ConsentOutcome.confirmAge;
    await pause.begin();
    return ConsentOutcome.tooYoung;
  }
}

/// The consent screen's notifier; disposed with the screen.
final consentControllerProvider = NotifierProvider.autoDispose<ConsentController, ConsentState>(ConsentController.new);
