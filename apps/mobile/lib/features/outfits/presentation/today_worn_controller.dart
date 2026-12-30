import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_log.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/subscription/providers.dart';
import '../domain/calendar.dart';
import '../providers.dart';

@immutable
class TodayWornState {
  const TodayWornState({this.today, this.busy = false, this.locked = false});

  /// Today's calendar day as last read or set (any outfit; null: none, or
  /// not read).
  final CalendarEntry? today;

  /// "Bugun kiydim" is being sent.
  final bool busy;

  /// The server refused it as Premium-only (B11): the button stays off for
  /// the rest of this visit (another tap would be refused too).
  final bool locked;
}

/// "Bugun kiydim" on a saved outfit's page: puts the outfit on today as
/// worn, replacing another outfit planned for today; tapped again
/// ("Bugun kiyildi") it takes the mark back and the outfit stays planned.
/// ONE request per tap, never retried automatically.
class TodayWornController extends Notifier<TodayWornState> {
  TodayWornController(this.outfitId);
  final String outfitId;

  /// Counts reads and changes: a read that a newer one, or a tap, overtook is
  /// dropped.
  var _reads = 0;

  /// The calendar changed elsewhere while a tap was being sent.
  var _missed = false;

  @override
  TodayWornState build() {
    // Premium gained (B11): the button works again.
    refreshWhenPremiumGained(ref, () => state = TodayWornState(today: state.today, busy: state.busy));
    // Another outfit was put on today, on its page or in the calendar (this
    // one's own change is told while it is still being sent).
    ref.listen(calendarChangesProvider, (_, _) {
      state.busy ? _missed = true : unawaited(_load());
    });
    Future.microtask(_load);
    return const TodayWornState();
  }

  CalendarDate _today() => CalendarDate.tashkentToday(ref.read(calendarClockProvider)());

  /// Whether this outfit is marked worn today (a day read before midnight is
  /// no longer today).
  bool get wornToday => switch (state.today) {
    final day? => day.outfit.id == outfitId && day.worn && day.date == _today(),
    null => false,
  };

  Future<void> _load() async {
    final today = _today();
    final read = ++_reads;
    try {
      final days = await ref.read(outfitsRepositoryProvider).calendar(today, today);
      if (!ref.mounted || read != _reads) return;
      state = TodayWornState(today: days.where((d) => d.date == today).firstOrNull, locked: state.locked);
    } catch (error, stack) {
      // The button still works: it says "Bugun kiydim" until it is tapped.
      AppLog.info('today\'s calendar day not read: ${failureOf(error, stack).describe()}');
    }
  }

  /// Null when done (or another tap is still being sent); else why not.
  Future<ApiFailure?> toggle() async {
    if (state.busy || state.locked) return null;
    final worn = !wornToday;
    _reads++;
    _missed = false;
    state = TodayWornState(today: state.today, busy: true);
    // Told even when the page is gone by the time the server answers.
    final changes = ref.read(calendarChangesProvider.notifier);
    final made = ref.read(generateControllerProvider.notifier);
    try {
      final entry = await ref.read(outfitsRepositoryProvider).setDay(_today(), outfitId: outfitId, worn: worn);
      changes.changed();
      if (!ref.mounted) return null;
      state = TodayWornState(today: entry);
      ref.invalidate(calendarControllerProvider);
      return null;
    } catch (error, stack) {
      final f = failureOf(error, stack);
      // The outfit was deleted elsewhere: gone from its days.
      if (f is ApiHttpFailure && f.code == ApiErrorCode.notFound) {
        changes.changed();
        made.outfitGone(outfitId);
      }
      if (!ref.mounted) return f;
      AppLog.info('"Bugun kiydim" not set: ${f.describe()}');
      state = TodayWornState(today: state.today, locked: f.needsPremium);
      if (_missed) unawaited(_load());
      return f;
    }
  }
}
