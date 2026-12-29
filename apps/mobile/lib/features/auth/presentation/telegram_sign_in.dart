import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_policy/app_policy.dart';
import '../../../core/app_policy/providers.dart';
import '../../../core/contact_code/contact_code_flow.dart' show ContactCodeFlow, contactCodeClockProvider;
import '../../../core/l10n/l10n.dart';
import '../../../core/language/providers.dart';
import '../../../core/links/link_launcher.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/failure_words.dart';
import '../../../core/session/providers.dart';
import '../../../core/session/session_controller.dart' show SignInRefused;
import '../data/telegram_attempt.dart';
import '../providers.dart';

@immutable
class TelegramSignInState {
  const TelegramSignInState({
    this.attempt,
    this.step,
    this.starting = false,
    this.busy = false,
    this.error,
    this.codeRejected = false,
    this.blocked = false,
    this.notOpened = false,
  });

  /// The attempt under way; null when there is none, or it ended.
  final TelegramAttempt? attempt;

  /// The step to show. It outlives the attempt: a page that is being left
  /// keeps what it shows.
  final TelegramStep? step;

  /// A new attempt is being asked for.
  final bool starting;

  /// The bot's code is being checked.
  final bool busy;

  /// Why the last code did not sign in, in the app's language.
  final String? error;

  /// The server said the code is wrong ([error] counts the tries left): the
  /// boxes are marked until the user types again.
  final bool codeRejected;

  /// The account is blocked: [error] is shown with the support contacts.
  final bool blocked;

  /// Nothing on the phone opened the bot's link.
  final bool notOpened;

  @override
  String toString() => 'TelegramSignInState($step, attempt: ${attempt != null})';
}

/// Signing in through the Lookly Telegram bot (docs/plan/TG-telegram-bot.md,
/// TG2): [start] makes an attempt, [open] shows it in Telegram, [verify]
/// signs in with the bot's code. When the number has an account this Telegram
/// is not linked to, `TelegramProofFlow` does the one SMS code that needs.
///
/// The attempt is kept in the secure storage while it goes on, as the phone
/// may end the app while Telegram is in front, and is removed however it
/// ends: signed in (this way or another), expired, started again, left, or
/// Telegram sign-in switched off.
class TelegramSignIn extends Notifier<TelegramSignInState> {
  /// How long the server keeps an attempt whose code was right, from its
  /// refusal (`telegramProofTime` in apps/api/internal/accounts).
  static const proofTime = Duration(minutes: 10);

  late final TelegramAttemptStore _store = ref.read(telegramAttemptStoreProvider);

  /// The attempt an earlier run of the app left has been looked for.
  Future<void> get restored => _restored;
  late Future<void> _restored;

  /// Something was started or ended since the app started: what the storage
  /// held then is no longer of interest.
  bool _touched = false;

  /// Counts [discard]s: a [start] that finds another count when its answer
  /// comes was given up meanwhile.
  int _discards = 0;

  @override
  TelegramSignInState build() {
    ref.listen(authStateProvider.select((auth) => auth.hasSession), (_, hasSession) {
      if (hasSession) discard();
    });
    // Off until the first answer of the server says otherwise, so an attempt
    // restored before that answer waits for it.
    void switchesRead() {
      if (_switchedOff) discard();
    }

    ref.listen(featureCheckProvider.select((check) => check.known), (_, _) => switchesRead());
    ref.listen(featureSwitchesProvider.select((f) => f.telegramSignIn), (_, _) => switchesRead());
    _restored = Future.microtask(_restore);
    return const TelegramSignInState();
  }

  DateTime _now() => ref.read(contactCodeClockProvider)();

  bool get _hasSession => ref.read(authStateProvider).hasSession;

  /// The server said that Telegram sign-in is off.
  bool get _switchedOff => ref.read(featureCheckProvider).known && !ref.read(featureSwitchesProvider).telegramSignIn;

  Future<void> _restore() async {
    final attempt = await _store.read(_now());
    if (attempt == null || !ref.mounted || _touched) return;
    if (_hasSession) return discard();
    state = TelegramSignInState(attempt: attempt, step: attempt.step);
  }

  void _keep(TelegramAttempt attempt) => unawaited(_store.save(attempt));

  /// Ends the attempt, and one that is being asked for. What the page shows
  /// stays until it is left.
  void discard() {
    _touched = true;
    _discards++;
    unawaited(_store.remove());
    if (state.attempt == null && !state.starting) return;
    state = TelegramSignInState(step: state.step, busy: state.busy, error: state.error, blocked: state.blocked);
  }

  void _end(TelegramStep how) {
    discard();
    state = TelegramSignInState(step: how);
  }

  /// The server no longer knows the attempt.
  void over() => _end(TelegramStep.over);

  /// The number has an account and no SMS code can be sent.
  void notLinked() => _end(TelegramStep.notLinked);

  /// The time of the attempt passed while the app was open. Not looked at
  /// while the server is asked about it, for the SMS proof too ([proofBusy]):
  /// its answer comes first.
  void checkDeadline({required bool proofBusy}) {
    final attempt = state.attempt;
    if (attempt != null && !state.busy && !proofBusy && !attempt.deadline.isAfter(_now())) over();
  }

  /// How long the attempt still lasts; null when there is none.
  Duration? timeLeft() => state.attempt?.deadline.difference(_now());

  /// Asks the server for a new attempt, in place of an earlier one. When it
  /// started, [open] is next; when it did not, `error` says why, if there is
  /// anything to say: not when another call is still asking, nor when the
  /// attempt was given up or someone signed in before the answer came. When
  /// Telegram sign-in is off, the feature switches say so from then on.
  Future<({bool started, String? error})> start() async {
    ({bool started, String? error}) not([String? why]) => (started: false, error: why);
    if (state.starting) return not();
    discard();
    final discards = _discards;
    bool givenUp() => !ref.mounted || _discards != discards;
    state = TelegramSignInState(step: state.step, starting: true);
    try {
      final attempt = await ref
          .read(telegramSignInRepositoryProvider)
          .start(language: ref.read(currentLanguageProvider).value.name, now: _now);
      if (givenUp()) return not(_whyGivenUp());
      // Before Telegram comes to the front: the phone may end the app then.
      await _store.save(attempt);
      // Given up during that: its removal came after the write.
      if (givenUp()) return not(_whyGivenUp());
      state = TelegramSignInState(attempt: attempt, step: attempt.step);
      return (started: true, error: null);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('Telegram sign-in not started: ${_described(f)}');
      if (givenUp()) return not(_whyGivenUp());
      state = TelegramSignInState(step: state.step);
      if (_codeOf(f) == ApiErrorCode.featureDisabled) {
        ref.read(featureSwitchesProvider.notifier).switchedOff(AppFeature.telegramSignIn);
        return not(AppStrings.current.telegramSwitchedOff);
      }
      return not(f.tooManyTriesMessage ?? f.userMessage);
    }
  }

  /// What to tell the user about a start that was given up: only that Telegram
  /// sign-in went off, as they asked for it and did nothing else.
  String? _whyGivenUp() => ref.mounted && !_hasSession && _switchedOff ? AppStrings.current.telegramSwitchedOff : null;

  /// Opens the attempt in Telegram, or in the browser when the phone has no
  /// Telegram; the same link every time.
  Future<void> open() async {
    final attempt = state.attempt;
    if (attempt == null) return;
    var opened = false;
    try {
      opened = await ref.read(linkLauncherProvider)(attempt.url);
    } on Object catch (e) {
      AppLog.info('Telegram not opened (${e.runtimeType})');
    }
    if (!ref.mounted || state.attempt?.id != attempt.id || state.notOpened == !opened) return;
    state = TelegramSignInState(attempt: state.attempt, step: state.step, busy: state.busy, notOpened: !opened);
  }

  /// Checks the six digits the bot sent. The right ones sign in, and the
  /// router leaves the sign-in pages.
  Future<void> verify(String code) async {
    final attempt = state.attempt;
    if (attempt == null || state.busy) return;
    if (!ContactCodeFlow.sixDigits.hasMatch(code)) return _say(AppStrings.current.codeIncomplete);
    state = TelegramSignInState(attempt: attempt, step: state.step, busy: true);
    try {
      await ref
          .read(sessionControllerProvider)
          .signInWithTelegram(attemptId: attempt.id, secret: attempt.secret, code: code);
      if (ref.mounted) _say(null);
    } on SignInRefused catch (e) {
      // Nothing was sent: the session there is decides where the user goes.
      AppLog.info('Telegram code not sent: ${e.reason}');
      if (ref.mounted) _say(null);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('Telegram code not accepted: ${_described(f)}');
      if (ref.mounted) _refused(f);
    }
  }

  void _refused(ApiFailure f) {
    switch (_codeOf(f)) {
      case ApiErrorCode.phoneCodeInvalid:
        state = TelegramSignInState(
          attempt: state.attempt,
          step: state.step,
          codeRejected: true,
          error: f.serverText ?? f.userMessage,
        );
      case ApiErrorCode.telegramSignInExpired:
        over();
      case ApiErrorCode.telegramProofRequired:
        final attempt = state.attempt?.at(TelegramStep.proof, deadline: _now().add(proofTime));
        if (attempt == null) return over();
        state = TelegramSignInState(attempt: attempt, step: attempt.step);
        _keep(attempt);
      case ApiErrorCode.telegramNotLinked:
        notLinked();
      case ApiErrorCode.featureDisabled:
        // The attempt goes with the switch.
        _say(AppStrings.current.telegramSwitchedOff);
        ref.read(featureSwitchesProvider.notifier).switchedOff(AppFeature.telegramSignIn);
      case ApiErrorCode.accountBlocked:
        discard();
        state = TelegramSignInState(step: state.step, blocked: true, error: f.userMessage);
      default:
        _say(f.tooManyTriesMessage ?? f.userMessage);
    }
  }

  void _say(String? error) => state = TelegramSignInState(attempt: state.attempt, step: state.step, error: error);

  /// The user typed in the boxes: what was said about the last code no longer
  /// applies; a blocked account's notice stays.
  void codeEdited() {
    if (state.blocked || (state.error == null && !state.notOpened)) return;
    _say(null);
  }

  /// The SMS proof moved between its explanation and its code; [phone] and
  /// [resendAt] are of the last SMS code.
  void proofAt(TelegramStep step, {String? phone, DateTime? resendAt}) {
    final attempt = state.attempt?.at(step, phone: phone, resendAt: resendAt);
    if (attempt == null) return;
    state = TelegramSignInState(attempt: attempt, step: step);
    _keep(attempt);
  }

  static String _described(ApiFailure f) => '${f.runtimeType}${f is ApiHttpFailure ? ' ${f.code.wire}' : ''}';

  static ApiErrorCode? _codeOf(ApiFailure f) => f is ApiHttpFailure ? f.code : null;
}
