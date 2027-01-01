import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_log.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/foreground_poll.dart';
import '../../../core/session/providers.dart';
import '../domain/purchase_check.dart';
import '../providers.dart';

/// "Oxirgi tekshiruvlar" and how many checks are left today. Read when the
/// page opens and again after every change, when the app comes back and at
/// midnight in Tashkent (a new day's checks; tried again
/// [midnightRetries] times at most when that read fails); while a listed check is
/// analysing, read after growing waits. A failed repeat keeps what is shown.
class RecentChecksController extends AsyncNotifier<RecentChecks> {
  static const firstWait = Duration(seconds: 3);
  static const lastWait = Duration(seconds: 30);

  /// How many times a failed read at midnight is tried again: after 1, 2, 4,
  /// 8 and 16 minutes.
  static const midnightRetries = 5;
  static const _midnightRetry = Duration(minutes: 1);

  late final _poll = ForegroundPoll(first: firstWait, last: lastWait, read: () => unawaited(refresh()));

  /// Counts the reads and changes: an answer older than the latest is not
  /// applied.
  int _version = 0;

  /// The version of the last [refresh] that was applied.
  int _applied = 0;

  /// An expired picture reads the list again at most this often.
  static const _pictureReload = Duration(seconds: 30);
  DateTime? _pictureReloadedAt;

  @override
  Future<RecentChecks> build() async {
    ref.watch(authStateProvider.select((s) => s.user?.id));
    ref.watch(userDataReloadsProvider); // read again after the maintenance mode
    _poll.stop();
    final version = ++_version;
    ref.onDispose(_poll.stop);
    // A discarded check leaves the list at once; one that could not be
    // deleted is read again.
    ref.listen(discardedChecksProvider, (before, now) {
      if (now.length < (before?.length ?? 0)) {
        unawaited(refresh());
      } else if (state.value case final recent?) {
        state = AsyncData(_kept(recent));
      }
    });
    final back = AppLifecycleListener(onShow: _cameBack);
    ref.onDispose(back.dispose);
    _readAtMidnight();
    try {
      final recent = _kept(await ref.read(purchaseCheckRepositoryProvider).list());
      if (!ref.mounted) return recent;
      if (_applied > version) return state.requireValue; // a refresh was faster
      _schedule(recent);
      return recent;
    } catch (error, stack) {
      if (ref.mounted && _applied > version) return state.requireValue;
      throw failureOf(error, stack);
    }
  }

  /// Without the checks being deleted.
  RecentChecks _kept(RecentChecks recent) {
    final discarded = ref.read(discardedChecksProvider);
    return RecentChecks([
      for (final c in recent.checks)
        if (!discarded.contains(c.id)) c,
    ], recent.remainingToday);
  }

  /// Another day may have begun. While a check is analysed the poll reads
  /// by itself on return.
  void _cameBack() {
    if (!_analysing(state.value)) unawaited(refresh());
  }

  void _readAtMidnight() {
    final now = ref.read(buyingClockProvider)().toUtc().add(const Duration(hours: 5)); // Tashkent
    // A little after it: the server's clock decides.
    final wait = DateTime.utc(now.year, now.month, now.day + 1).difference(now) + const Duration(seconds: 5);
    _after(wait, () {
      unawaited(_readNewDay(_version));
      _readAtMidnight();
    });
  }

  /// Reads the new day's number, unless a read later than [since] already
  /// has.
  Future<void> _readNewDay(int since, [int retried = 0]) async {
    if (_applied > since) return;
    await refresh();
    if (!ref.mounted || _applied > since || retried == midnightRetries) return;
    _after(_midnightRetry * (1 << retried), () => unawaited(_readNewDay(since, retried + 1)));
  }

  void _after(Duration wait, void Function() run) => ref.onDispose(Timer(wait, run).cancel);

  /// A picture's address ran out: the list is read again for a new one.
  void pictureExpired() {
    final now = DateTime.now();
    if (_pictureReloadedAt case final at? when now.difference(at).abs() < _pictureReload) return;
    _pictureReloadedAt = now;
    unawaited(refresh());
  }

  Future<void> refresh() async {
    _poll.cancel();
    final version = ++_version;
    try {
      final recent = await ref.read(purchaseCheckRepositoryProvider).list();
      if (!ref.mounted || version != _version) return;
      _applied = version;
      state = AsyncData(_kept(recent));
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted || version != _version) return;
      AppLog.info('recent checks not read: ${f.describe()}');
      if (!state.hasValue) state = AsyncError(f, stack);
    }
    if (state.value case final recent?) _schedule(recent);
  }

  static bool _analysing(RecentChecks? recent) => recent?.checks.any((c) => c.state == CheckState.analysing) ?? false;

  void _schedule(RecentChecks recent) {
    if (_analysing(recent)) {
      _poll.next();
    } else {
      _poll.stop();
    }
  }
}
