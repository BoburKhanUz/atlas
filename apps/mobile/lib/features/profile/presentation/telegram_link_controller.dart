import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_log.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/failure_words.dart';
import '../../../core/network/request_outcome.dart';
import '../../../core/session/providers.dart';
import '../domain/telegram_link.dart';
import '../providers.dart';

@immutable
class TelegramLinkState {
  const TelegramLinkState({this.link, this.loading = false, this.failure, this.wanted, this.unlinking = false});

  /// As the server last said; null while that is not known.
  final TelegramLink? link;
  final bool loading;

  /// Why the last reading failed; a [link] read before stays.
  final ApiFailure? failure;

  /// What the user chose and the server has not answered yet.
  final TelegramNoticeSettings? wanted;
  final bool unlinking;

  bool get linked => link?.linked ?? false;

  /// Whether an account is linked; null while that is not known: nothing was
  /// read yet, or the last reading failed.
  bool? get knownLinked => failure == null ? link?.linked : null;

  /// The settings to show: the user's last choice at once.
  TelegramNoticeSettings? get settings => wanted ?? link?.settings;
}

/// The Telegram account linked to the user's account and what the bot sends
/// to it (docs/plan/TG-telegram-bot.md, TG3), read once per user and again
/// when its page opens. Linking one is `TelegramLinkFlow`'s.
class TelegramLinkController extends Notifier<TelegramLinkState> {
  /// Counts what makes an answer still on its way outdated: a newer change,
  /// another user.
  int _turn = 0;
  bool _saving = false;

  int _next() {
    _saving = false;
    return ++_turn;
  }

  bool _outdated(int turn) => !ref.mounted || turn != _turn;

  @override
  TelegramLinkState build() {
    final user = ref.watch(authStateProvider.select((s) => s.user?.id));
    ref.watch(userDataReloadsProvider); // read again after the maintenance mode
    _next();
    if (user == null) return const TelegramLinkState();
    Future.microtask(reread);
    return const TelegramLinkState(loading: true);
  }

  /// Reads it again, unless a change is on its way: its answer says it all.
  Future<void> refresh() async {
    if (state.loading || _saving || state.unlinking) return;
    state = TelegramLinkState(link: state.link, loading: true);
    await reread();
  }

  /// Reads it after something else changed it: what is still on its way began
  /// before that, and is dropped.
  Future<TelegramLink?> readAnew() {
    _next();
    state = TelegramLinkState(link: state.link, loading: true);
    return reread();
  }

  /// What the server has now; null when it cannot be read, or when something
  /// newer came meanwhile.
  Future<TelegramLink?> reread() async {
    if (!ref.mounted) return null;
    final turn = _turn;
    try {
      final link = await ref.read(telegramLinkRepositoryProvider).get();
      if (_outdated(turn)) return null;
      state = TelegramLinkState(link: link);
      return link;
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('Telegram link not read: ${f.describe()}');
      if (!_outdated(turn)) state = TelegramLinkState(link: state.link, failure: f);
      return null;
    }
  }

  /// The server's answer to a linking.
  void replace(TelegramLink link) {
    _next();
    state = TelegramLinkState(link: link);
  }

  /// Shows [settings] at once and has the server keep them. What is chosen
  /// while that runs is sent after it, the last choice alone. Returns why it
  /// failed, to be told; the switches then show what the server has.
  Future<String?> change(TelegramNoticeSettings settings) async {
    if (state.link?.settings == null || state.unlinking) return null;
    if (_saving) {
      state = TelegramLinkState(link: state.link, wanted: settings);
      return null;
    }
    final turn = _next();
    _saving = true;
    var sent = settings;
    state = TelegramLinkState(link: state.link, wanted: sent);
    try {
      while (true) {
        final link = await ref.read(telegramLinkRepositoryProvider).save(sent);
        if (_outdated(turn)) return null;
        final wanted = state.wanted;
        if (wanted == null || wanted == sent) {
          state = TelegramLinkState(link: link);
          return null;
        }
        state = TelegramLinkState(link: link, wanted: wanted);
        sent = wanted;
      }
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('Telegram notifications not saved: ${f.describe()}');
      if (_outdated(turn)) return null;
      // From here a new choice is a change of its own.
      _saving = false;
      final last = state.wanted;
      state = TelegramLinkState(link: state.link);
      // The answer was lost, or there is no link any more: the server says
      // how it stands.
      if (!definitelyNoEffect(f) || _codeOf(f) == ApiErrorCode.conflict) {
        final now = await reread();
        if (now != null && now.settings == last) return null;
        if (_codeOf(f) == ApiErrorCode.conflict && now != null && !now.linked) return null;
      }
      return f.tooManyTriesMessage ?? f.userMessage;
    } finally {
      if (turn == _turn) _saving = false;
    }
  }

  /// Unlinks the account. `error` says why it did not, if there is anything
  /// to say.
  Future<({bool unlinked, String? error})> unlink() async {
    if (!state.linked || state.unlinking) return (unlinked: false, error: null);
    final turn = _next();
    state = TelegramLinkState(link: state.link, unlinking: true);
    try {
      final repository = ref.read(telegramLinkRepositoryProvider);
      final link = await ref.read(methodProofGateProvider.notifier).proven(repository.unlink);
      if (_outdated(turn)) return (unlinked: false, error: null);
      state = TelegramLinkState(link: link);
      return (unlinked: true, error: null);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('Telegram not unlinked: ${f.describe()}');
      if (_outdated(turn)) return (unlinked: false, error: null);
      // Lost on the way, or the last way in: the server says how it stands.
      if (!definitelyNoEffect(f) || _codeOf(f) == ApiErrorCode.telegramLastSignIn) {
        final now = await reread();
        if (_outdated(turn)) return (unlinked: false, error: null);
        if (now != null && !now.linked) return (unlinked: true, error: null);
      }
      state = TelegramLinkState(link: state.link, failure: state.failure);
      return (unlinked: false, error: f.tooManyTriesMessage ?? f.userMessage);
    }
  }

  static ApiErrorCode? _codeOf(ApiFailure f) => f is ApiHttpFailure ? f.code : null;
}
