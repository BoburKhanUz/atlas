import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_log.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/subscription/providers.dart';
import '../../../core/time/refresh_throttle.dart';
import '../data/outfits_repository.dart';
import '../domain/calendar.dart';
import '../domain/outfit.dart';
import '../providers.dart';

enum CalendarStatus { loading, ready, failed }

@immutable
class CalendarState {
  const CalendarState({
    required this.month,
    required this.today,
    this.status = CalendarStatus.loading,
    this.days = const {},
    this.busy,
    this.failure,
  });

  /// The first day of the month on screen.
  final CalendarDate month;

  /// Today in Tashkent, as of the last read or change.
  final CalendarDate today;
  final CalendarStatus status;

  /// The shown month's days that have an outfit.
  final Map<CalendarDate, CalendarEntry> days;

  /// The day a change is being sent for (one at a time).
  final CalendarDate? busy;

  /// The last read's failure (a failed re-read keeps the days on screen).
  final ApiFailure? failure;

  bool get canGoForward => month.isBefore(CalendarWindow.lastMonth(today));

  CalendarState copyWith({
    CalendarDate? month,
    CalendarDate? today,
    CalendarStatus? status,
    Map<CalendarDate, CalendarEntry>? days,
    CalendarDate? Function()? busy,
    ApiFailure? Function()? failure,
  }) => CalendarState(
    month: month ?? this.month,
    today: today ?? this.today,
    status: status ?? this.status,
    days: days ?? this.days,
    busy: busy == null ? this.busy : busy(),
    failure: failure == null ? this.failure : failure(),
  );
}

/// The Kalendar tab: one month at a time, and the changes made from a day's
/// sheet. Every change is ONE request, never retried automatically; the
/// screen shows a change's failure and the day keeps what it had.
class CalendarController extends Notifier<CalendarState> {
  late RefreshThrottle _images;

  /// Counts reads: a read that a newer one replaced (another month) is dropped.
  var _reads = 0;

  /// The day whose month is being opened ([openMonthOf]).
  CalendarDate? _opening;

  CalendarDate _today() => CalendarDate.tashkentToday(ref.read(calendarClockProvider)());

  @override
  CalendarState build() {
    _images = RefreshThrottle.forSignedUrls(ref);
    final today = _today();
    // A month refused as Premium-only is read again once Premium is on (B11).
    refreshWhenPremiumGained(ref, () => unawaited(refresh()));
    Future.microtask(_load);
    return CalendarState(month: today.firstOfMonth, today: today);
  }

  void previousMonth() => _show(state.month.addMonths(-1));

  void nextMonth() {
    if (state.canGoForward) _show(state.month.addMonths(1));
  }

  /// Opens the month of [day] for its sheet and says how that stands. The
  /// month is read once per request: when it is another one, when its last
  /// read failed, and when a new day began since.
  CalendarStatus openMonthOf(CalendarDate day) {
    if (_opening != day) {
      _opening = day;
      if (state.month != day.firstOfMonth || state.status == CalendarStatus.failed || state.today != _today()) {
        _show(day.firstOfMonth);
      }
    }
    if (state.status != CalendarStatus.loading) _opening = null;
    return state.status;
  }

  void _show(CalendarDate month) {
    state = CalendarState(month: month, today: _today());
    unawaited(_load());
  }

  Future<void> refresh() async {
    if (state.status == CalendarStatus.loading) return;
    await _load();
  }

  /// A day's signed image URL expired: read the month again, at most once
  /// per [signedUrlRefreshInterval].
  Future<void> refreshImages() => _images.run(refresh, later: _refreshImagesLater);

  void _refreshImagesLater() {
    if (ref.mounted) unawaited(refreshImages());
  }

  Future<void> _load() async {
    final read = ++_reads;
    final month = state.month;
    try {
      final entries = await ref.read(outfitsRepositoryProvider).calendar(month, month.lastOfMonth);
      if (!ref.mounted || read != _reads) return;
      state = state.copyWith(
        status: CalendarStatus.ready,
        today: _today(),
        days: Map.unmodifiable({for (final e in entries) e.date: e}),
        failure: () => null,
      );
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted || read != _reads) return;
      AppLog.info('calendar not loaded: ${f.describe()}');
      state = state.copyWith(
        status: state.status == CalendarStatus.ready ? CalendarStatus.ready : CalendarStatus.failed,
        failure: () => f,
      );
    }
  }

  /// Puts [outfit] on [date]: a past day as worn, today keeping its "worn"
  /// mark, a later day as a plan. Null when done (or nothing was sent: a day
  /// outside the windows, or another change still running); else why not.
  Future<ApiFailure?> choose(CalendarDate date, OutfitSummary outfit) {
    final today = _today();
    final worn = date.isBefore(today) || (date == today && (state.days[date]?.worn ?? false));
    return _put(date, outfit.id, worn: worn);
  }

  /// Marks [date]'s outfit worn, or takes the mark back: today keeps the
  /// outfit as a plan, a past day (which only holds worn outfits) is cleared.
  Future<ApiFailure?> setWorn(CalendarDate date, {required bool worn}) async {
    final entry = state.days[date];
    if (entry == null) return null;
    if (!worn && date.isBefore(_today())) return clear(date);
    return _put(date, entry.outfit.id, worn: worn);
  }

  /// Removes [date]'s outfit.
  Future<ApiFailure?> clear(CalendarDate date) => _change(date, (repo) async {
    await repo.clearDay(date);
    return null;
  });

  Future<ApiFailure?> _put(CalendarDate date, String outfitId, {required bool worn}) =>
      _change(date, (repo) => repo.setDay(date, outfitId: outfitId, worn: worn));

  Future<ApiFailure?> _change(CalendarDate date, Future<CalendarEntry?> Function(OutfitsRepository repo) send) async {
    final today = _today();
    if (state.busy != null || state.status != CalendarStatus.ready || !CalendarWindow.canChange(date, today)) {
      return null;
    }
    state = state.copyWith(busy: () => date, today: today);
    // Told even when the screen is gone by the time the server answers: the
    // morning reminder shows the day's outfit.
    final changes = ref.read(calendarChangesProvider.notifier);
    try {
      final entry = await send(ref.read(outfitsRepositoryProvider));
      changes.changed();
      if (!ref.mounted) return null;
      final days = Map.of(state.days);
      if (date.firstOfMonth == state.month) {
        if (entry == null) {
          days.remove(date);
        } else {
          days[date] = entry;
        }
      }
      state = state.copyWith(busy: () => null, days: Map.unmodifiable(days));
      return null;
    } catch (error, stack) {
      final f = failureOf(error, stack);
      // The outfit was deleted elsewhere: it is gone from every day.
      final gone = f is ApiHttpFailure && f.code == ApiErrorCode.notFound;
      if (gone) changes.changed();
      if (!ref.mounted) return f;
      AppLog.info('calendar day not changed: ${f.describe()}');
      state = state.copyWith(busy: () => null);
      // Read the month again without it.
      if (gone) unawaited(_load());
      return f;
    }
  }
}
