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

  @override
  TodayWornState build() {
    // Premium gained (B11): the button works again.
    refreshWhenPremiumGained(ref, () => state = TodayWornState(today: state.today, busy: state.busy));
    Future.microtask(_load);
    return const TodayWornState();
  }

  CalendarDate _today() => CalendarDate.tashkentToday(ref.read(calendarClockProvider)());

  /// Whether this outfit is marked worn today.
  bool get wornToday => state.today?.outfit.id == outfitId && state.today!.worn;

  Future<void> _load() async {
    final today = _today();
    try {
      final days = await ref.read(outfitsRepositoryProvider).calendar(today, today);
      if (!ref.mounted || state.busy) return;
      state = TodayWornState(today: days.where((d) => d.date == today).firstOrNull);
    } catch (error, stack) {
      // The button still works: it says "Bugun kiydim" until it is tapped.
      AppLog.info('today\'s calendar day not read: ${failureOf(error, stack).describe()}');
    }
  }

  /// Null when done (or another tap is still being sent); else why not.
  Future<ApiFailure?> toggle() async {
    if (state.busy || state.locked) return null;
    final worn = !wornToday;
    state = TodayWornState(today: state.today, busy: true);
    // Told even when the page is gone by the time the server answers.
    final changes = ref.read(calendarChangesProvider.notifier);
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
      if (f is ApiHttpFailure && f.code == ApiErrorCode.notFound) changes.changed();
      if (!ref.mounted) return f;
      AppLog.info('"Bugun kiydim" not set: ${f.describe()}');
      state = TodayWornState(today: state.today, locked: f.needsPremium);
      return f;
    }
  }
}
