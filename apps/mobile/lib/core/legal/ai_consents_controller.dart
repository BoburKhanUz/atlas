import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logging/app_log.dart';
import '../network/api_failure.dart';
import '../network/providers.dart';
import '../session/providers.dart';
import 'ai_consents.dart';
import 'legal_version.dart';
import 'providers.dart';

@immutable
class AiConsentsState {
  const AiConsentsState({this.consents, this.failure, this.changing = false});

  /// As the server last said; null before the first answer.
  final AiConsents? consents;

  /// Why the last read failed; null once one succeeds.
  final ApiFailure? failure;

  /// A change is being sent: another waits for it.
  final bool changing;

  /// The server said a consent is missing. Not known yet is not "missing":
  /// the request goes out and the server decides.
  bool get knownMissing => !(consents?.allowAi ?? true);
}

/// The signed-in user's AI consents. Read when a screen first needs them,
/// again after AI_CONSENT_REQUIRED (one was withdrawn on another device, or
/// lapsed with new legal texts), and for each user anew.
class AiConsentsController extends Notifier<AiConsentsState> {
  /// Goes up with every user, change and read: an answer to a read that is
  /// no longer the latest word is dropped.
  int _version = 0;

  /// The read under way, null when none is.
  Future<void>? _reading;

  /// The consents are being asked for: a second tap meanwhile asks nothing.
  bool asking = false;

  @override
  AiConsentsState build() {
    final user = ref.watch(authStateProvider.select((s) => s.user?.id));
    ref.watch(userDataReloadsProvider); // read again after the maintenance mode
    _version++;
    if (user == null) return const AiConsentsState();
    final refusals = ref.watch(aiConsentRefusalsProvider).stream.listen((_) => unawaited(refresh()));
    ref.onDispose(refusals.cancel);
    unawaited(Future.microtask(refresh));
    return const AiConsentsState();
  }

  /// Ends when the consents are known, or could not be read: whether to ask
  /// is known after it. A first read that failed before is tried again. Not
  /// waited for longer than [readPatience] (a slow network).
  Future<void> firstRead() async {
    if (state.consents == null) await _firstAnswer().timeout(readPatience, onTimeout: () {});
  }

  Future<void> _firstAnswer() async {
    await (_reading ?? refresh());
    // A newer read took this one's place: its answer is the one that counts.
    while (ref.mounted && state.consents == null && _reading != null) {
      await _reading;
    }
  }

  static const readPatience = Duration(seconds: 3);

  Future<void> refresh() {
    late final Future<void> read;
    read = _read().whenComplete(() {
      if (identical(_reading, read)) _reading = null;
    });
    return _reading = read;
  }

  Future<void> _read() async {
    if (!ref.mounted || state.changing) return;
    final version = ++_version;
    try {
      final consents = await ref.read(legalRepositoryProvider).consents();
      if (!ref.mounted || version != _version) return;
      state = AiConsentsState(consents: consents);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted || version != _version) return;
      AppLog.info('consents not read: ${f.describe()}');
      state = AiConsentsState(consents: state.consents, failure: f);
    }
  }

  /// Gives [purposes] one after the other, each its own record. Returns why
  /// it stopped, or null when all are given; those given before a failure
  /// stay given and are shown so. Ignored (null) while another change runs.
  Future<ApiFailure?> give(Iterable<ConsentPurpose> purposes) => _change(purposes, granted: true);

  /// Withdraws one; the server stops using the data for it at once.
  Future<ApiFailure?> withdraw(ConsentPurpose purpose) => _change([purpose], granted: false);

  Future<ApiFailure?> _change(Iterable<ConsentPurpose> purposes, {required bool granted}) async {
    if (state.changing) return null;
    final version = ++_version;
    final repository = ref.read(legalRepositoryProvider);
    state = AiConsentsState(consents: state.consents, changing: true);
    try {
      // A consent is given to the texts the user can read behind the links.
      final legalVersion = granted ? await currentLegalVersion(ref) : null;
      for (final purpose in purposes) {
        // Another user signed in, or this one left: nothing more is sent.
        if (!ref.mounted || version != _version) return null;
        final consents = await repository.changeConsent(purpose, acceptedLegalVersion: legalVersion);
        if (!ref.mounted || version != _version) return null;
        state = AiConsentsState(consents: consents, changing: true);
      }
      state = AiConsentsState(consents: state.consents);
      return null;
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('consent not changed: ${f.describe()}');
      if (!ref.mounted || version != _version) return f;
      if (legalTextsChanged(f)) ref.invalidate(legalDocumentsProvider);
      state = AiConsentsState(consents: state.consents);
      // The answer may have been lost after the server stored the change.
      unawaited(refresh());
      return f;
    }
  }
}
