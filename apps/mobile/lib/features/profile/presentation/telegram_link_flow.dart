import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_policy/app_policy.dart';
import '../../../core/app_policy/providers.dart';
import '../../../core/contact_code/contact_code_flow.dart' show ContactCodeFlow, contactCodeClockProvider;
import '../../../core/l10n/l10n.dart';
import '../../../core/links/link_launcher.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/failure_words.dart';
import '../../../core/network/request_outcome.dart';
import '../../../core/session/providers.dart';
import '../data/telegram_link_attempt.dart';
import '../providers.dart';

/// Where the linking of a Telegram account stands. The first goes on; the
/// others are how one ended.
enum TelegramLinkStep {
  /// The user gets the code from the bot and types it.
  code,

  /// It expired, was used or took too many wrong codes: only a new one goes
  /// on.
  over,

  /// The code was right, and that Telegram account is another Lookly
  /// account's; whose is never said.
  inUse,
}

@immutable
class TelegramLinkFlowState {
  const TelegramLinkFlowState({
    this.attempt,
    this.step,
    this.starting = false,
    this.busy = false,
    this.error,
    this.codeRejected = false,
    this.notOpened = false,
  });

  /// The linking under way; null when there is none, or it ended.
  final TelegramLinkAttempt? attempt;

  /// The step to show; null while nothing is being linked.
  final TelegramLinkStep? step;

  /// A new linking is being asked for.
  final bool starting;

  /// The bot's code is being checked.
  final bool busy;

  /// Why the last start or code failed, in the app's language.
  final String? error;

  /// The server said the code is wrong ([error] counts the tries left).
  final bool codeRejected;

  /// Nothing on the phone opened the bot's link.
  final bool notOpened;

  @override
  String toString() => 'TelegramLinkFlowState($step, attempt: ${attempt != null})';
}

/// Linking a Telegram account to the signed-in account through the Lookly bot
/// (docs/plan/TG-telegram-bot.md, TG3): [start] asks for a link and opens it
/// in Telegram, [verify] ends it with the bot's code.
///
/// The attempt is kept in the secure storage while it goes on, as the phone
/// may end the app while Telegram is in front, and is removed however it
/// ends: linked, expired, started again, left, the linking switched off, or
/// signed out (the server takes the code only from the session that began).
class TelegramLinkFlow extends Notifier<TelegramLinkFlowState> {
  late TelegramLinkAttemptStore _store;
  String? _user;

  /// The attempt an earlier run of the app left has been looked for.
  Future<void> get restored => _restored;
  Future<void> _restored = Future.value();

  /// Counts what gives an attempt up: an answer that finds another count is
  /// of no interest any more.
  int _discards = 0;

  @override
  TelegramLinkFlowState build() {
    _store = ref.read(telegramLinkAttemptStoreProvider);
    final session = ref.watch(sessionControllerProvider);
    _user = session.state.user?.id;
    _discards++;
    // Straight from the session: signed out, no screen listens to this.
    void heard() {
      if (session.state.user?.id == _user) return;
      discard();
      ref.invalidateSelf();
    }

    session.addListener(heard);
    ref.onDispose(() => session.removeListener(heard));
    // Off until the first answer of the server says otherwise, so an attempt
    // restored before that answer waits for it.
    void switchesRead() {
      if (_switchedOff) discard();
    }

    ref.listen(featureCheckProvider.select((check) => check.known), (_, _) => switchesRead());
    ref.listen(featureSwitchesProvider.select((f) => f.telegramNotifications), (_, _) => switchesRead());
    _restored = Future.microtask(_restore);
    return const TelegramLinkFlowState();
  }

  DateTime _now() => ref.read(contactCodeClockProvider)();

  bool get _switchedOff =>
      ref.read(featureCheckProvider).known && !ref.read(featureSwitchesProvider).telegramNotifications;

  Future<void> _restore() async {
    final user = _user;
    final discards = _discards;
    if (user == null) return;
    final attempt = await _store.read(user, _now());
    if (attempt == null || !ref.mounted || _discards != discards || state.starting) return;
    if (_switchedOff) return discard();
    state = TelegramLinkFlowState(attempt: attempt, step: TelegramLinkStep.code);
  }

  /// Ends the linking, and one that is being asked for: the page shows how
  /// the account stands.
  void discard() {
    _discards++;
    if (_user case final user?) unawaited(_store.remove(user));
    if (state.step != null || state.starting || state.error != null) state = const TelegramLinkFlowState();
  }

  /// The page is gone, however the app took it away: a linking still being
  /// asked for must not open Telegram over another page.
  void left() {
    if (ref.mounted && state.starting) discard();
  }

  void _end(TelegramLinkStep how) {
    discard();
    state = TelegramLinkFlowState(step: how);
  }

  /// The time passed while the app was open. Not looked at while a code is
  /// checked: its answer comes first.
  void checkDeadline() {
    final attempt = state.attempt;
    if (attempt != null && !state.busy && !attempt.deadline.isAfter(_now())) _end(TelegramLinkStep.over);
  }

  /// How long the attempt still lasts; null when there is none.
  Duration? timeLeft() => state.attempt?.deadline.difference(_now());

  /// The user proves a way to sign in first when the server asks for it (AP).
  Future<T> _proven<T>(Future<T> Function() change) => ref.read(methodProofGateProvider.notifier).proven(change);

  /// Asks the server for a new linking, in place of an earlier one, and opens
  /// it in Telegram. When it could not start, the state says why.
  Future<void> start() async {
    final user = _user;
    if (state.starting || state.busy || user == null) return;
    final step = state.step;
    discard();
    final discards = _discards;
    bool givenUp() => !ref.mounted || _discards != discards;
    // Begun again where the last one ended: that page stays meanwhile.
    state = TelegramLinkFlowState(step: step, starting: true);
    final repository = ref.read(telegramLinkRepositoryProvider);
    try {
      final attempt = await _proven(() => repository.start(now: _now));
      if (givenUp()) return;
      // Before Telegram comes to the front: the phone may end the app then.
      await _store.save(user, attempt);
      if (givenUp()) return;
      state = TelegramLinkFlowState(attempt: attempt, step: TelegramLinkStep.code);
      await open();
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('Telegram linking not started: ${f.describe()}');
      if (givenUp()) return;
      switch (_codeOf(f)) {
        case ApiErrorCode.featureDisabled:
          _switchOff();
        case ApiErrorCode.telegramAlreadyLinked:
          // Linked elsewhere meanwhile: the page shows it.
          final link = await ref.read(telegramLinkProvider.notifier).readAnew();
          if (!givenUp()) state = TelegramLinkFlowState(error: link?.linked ?? false ? null : f.userMessage);
        default:
          state = TelegramLinkFlowState(step: step, error: f.tooManyTriesMessage ?? f.userMessage);
      }
    }
  }

  void _switchOff() {
    discard();
    ref.read(featureSwitchesProvider.notifier).switchedOff(AppFeature.telegramNotifications);
  }

  /// Opens the linking in Telegram, or in the browser when the phone has no
  /// Telegram; the same link every time.
  Future<void> open() async {
    final attempt = state.attempt;
    if (attempt == null) return;
    final opened = await openLink(ref.read(linkLauncherProvider), attempt.url);
    if (!ref.mounted || !identical(state.attempt, attempt) || state.notOpened == !opened) return;
    state = TelegramLinkFlowState(attempt: attempt, step: state.step, busy: state.busy, notOpened: !opened);
  }

  /// Checks the six digits the bot sent: true when the account is linked now.
  Future<bool> verify(String code) async {
    final attempt = state.attempt;
    if (attempt == null || state.busy) return false;
    if (!ContactCodeFlow.sixDigits.hasMatch(code)) {
      _say(AppStrings.current.codeIncomplete);
      return false;
    }
    final user = _user;
    state = TelegramLinkFlowState(attempt: attempt, step: state.step, busy: true);
    try {
      final repository = ref.read(telegramLinkRepositoryProvider);
      final link = await _proven(() => repository.verify(code));
      if (!ref.mounted || _user != user) return false;
      ref.read(telegramLinkProvider.notifier).replace(link);
      discard();
      return true;
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('Telegram linking code not accepted: ${f.describe()}');
      if (!ref.mounted || _user != user) return false;
      final answer = _codeOf(f);
      // The code may have been taken and its answer lost, now or at the last
      // try: a used one is over like an expired one. The account says.
      if (!definitelyNoEffect(f) || answer == ApiErrorCode.telegramLinkExpired) {
        final link = await ref.read(telegramLinkProvider.notifier).readAnew();
        if (!ref.mounted || _user != user) return false;
        if (link?.linked ?? false) {
          discard();
          return true;
        }
      }
      // Given up meanwhile (switched off): nothing to say about its code.
      if (identical(state.attempt, attempt)) _refused(f);
      return false;
    }
  }

  void _refused(ApiFailure f) {
    switch (_codeOf(f)) {
      case ApiErrorCode.phoneCodeInvalid:
        state = TelegramLinkFlowState(
          attempt: state.attempt,
          step: state.step,
          codeRejected: true,
          error: f.serverText ?? f.userMessage,
        );
      case ApiErrorCode.telegramLinkExpired:
        _end(TelegramLinkStep.over);
      case ApiErrorCode.telegramInUse:
        _end(TelegramLinkStep.inUse);
      case ApiErrorCode.telegramAlreadyLinked:
        // Another Telegram account than the one of this code, linked
        // elsewhere meanwhile: the page shows it.
        discard();
        state = TelegramLinkFlowState(error: f.userMessage);
        unawaited(ref.read(telegramLinkProvider.notifier).readAnew());
      case ApiErrorCode.featureDisabled:
        _switchOff();
      default:
        _say(f.tooManyTriesMessage ?? f.userMessage);
    }
  }

  void _say(String? error) => state = TelegramLinkFlowState(attempt: state.attempt, step: state.step, error: error);

  /// The user typed in the boxes: what was said about the last code no longer
  /// applies.
  void codeEdited() {
    if (state.error != null || state.notOpened) _say(null);
  }

  static ApiErrorCode? _codeOf(ApiFailure f) => f is ApiHttpFailure ? f.code : null;
}
