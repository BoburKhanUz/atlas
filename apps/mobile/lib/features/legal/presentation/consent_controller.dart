import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/legal/providers.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/network/api_failure.dart';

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

/// Accepts the changed privacy policy and terms of use
/// (POST /api/v1/legal/consent) with the version of the texts behind the
/// screen's links, then lets the user into the app.
class ConsentController extends Notifier<ConsentState> {
  @override
  ConsentState build() => const ConsentState();

  /// Ignored while an attempt runs (double tap). A failure of any kind
  /// becomes [ConsentState.error].
  Future<void> accept() async {
    if (state.busy) return;
    state = ConsentState(busy: true, consentResets: state.consentResets);
    // Read now: once the texts are loaded the consent is sent, as it always
    // was, even if the screen closed meanwhile.
    final legalRepository = ref.read(legalRepositoryProvider);
    try {
      // The version of the texts behind the links is the one accepted.
      if (ref.read(legalDocumentsProvider).hasError) ref.invalidate(legalDocumentsProvider);
      final legal = await ref.read(legalDocumentsProvider.future);
      await legalRepository.accept(version: legal.version);
      if (!ref.mounted) return;
      ref.read(consentGateProvider).markAccepted();
      if (ref.mounted) state = ConsentState(consentResets: state.consentResets);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted) return;
      AppLog.info('consent not accepted: ${f.describe()}');
      var resets = state.consentResets;
      if (f is ApiHttpFailure && f.fieldErrors.any((e) => e.path == 'acceptedLegalVersion')) {
        // Changed again since they were loaded: load the new texts and ask again.
        ref.invalidate(legalDocumentsProvider);
        resets++;
      }
      state = ConsentState(
        error: f is ApiHttpFailure && f.fieldErrors.isNotEmpty ? f.fieldErrors.first.message : f.userMessage,
        consentResets: resets,
      );
    }
  }
}

/// The consent screen's notifier; disposed with the screen.
final consentControllerProvider = NotifierProvider.autoDispose<ConsentController, ConsentState>(ConsentController.new);
