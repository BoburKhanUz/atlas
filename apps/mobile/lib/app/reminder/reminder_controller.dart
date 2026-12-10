import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/logging/app_log.dart';
import '../../core/network/api_failure.dart';
import '../../core/session/auth_state.dart';
import '../../core/session/providers.dart';
import '../../features/outfits/domain/calendar.dart';
import '../../features/outfits/providers.dart';
import 'data/reminder_notifications.dart';
import 'data/reminder_store.dart';
import 'domain/reminder.dart';

/// Whether the phone lets the app show notifications.
enum ReminderPermission { unknown, granted, denied }

/// What Home's "Yoqish" ended with.
enum ReminderEnableResult {
  /// Permission given: the mornings are scheduled.
  enabled,

  /// Permission refused: the reminder is on but blocked, and Profile says why.
  refused,

  /// Nothing was done (still loading, another request running, or the user
  /// changed meanwhile).
  none,
}

@immutable
final class ReminderState {
  const ReminderState({required this.loaded, required this.settings, required this.permission, this.busy = false});

  /// Nobody signed in, or the settings still being read.
  static const idle = ReminderState(
    loaded: false,
    settings: ReminderSettings.initial,
    permission: ReminderPermission.unknown,
  );

  /// The signed-in user's settings are read.
  final bool loaded;
  final ReminderSettings settings;
  final ReminderPermission permission;

  /// Asking the phone for permission.
  final bool busy;

  /// Home's card: shown until it is answered, and not while the reminder is on.
  bool get cardVisible => loaded && !settings.cardDone && !settings.enabled;

  /// Mornings are scheduled.
  bool get active => settings.enabled && permission == ReminderPermission.granted;

  /// The user wants the reminder but the phone does not allow notifications.
  bool get blocked => settings.enabled && permission == ReminderPermission.denied;

  ReminderState copyWith({ReminderSettings? settings, ReminderPermission? permission, bool? busy}) => ReminderState(
    loaded: loaded,
    settings: settings ?? this.settings,
    permission: permission ?? this.permission,
    busy: busy ?? this.busy,
  );
}

/// The morning reminder (docs/plan/G3.md, Solution 5–7; ADR 0014).
///
/// It reads the signed-in user's settings, and while the reminder is on and
/// the phone allows notifications it schedules the next 14 mornings with
/// each day's text from the calendar. It schedules again when the app starts
/// or comes back, after any calendar change and after a change of the
/// settings; it removes them when the reminder is off, permission is gone or
/// the user signs out. Nothing about it is sent to the server.
class ReminderController extends Notifier<ReminderState> {
  String? _userId;

  /// Signed out, or the stored session could not be read (not while it is
  /// being read): every reminder is removed by the next run of the queue,
  /// whoever has signed in by then, so the next account never sees this
  /// one's outfits. Stays set until a removal (or a new schedule, which
  /// removes everything first) succeeds.
  bool _cancelPending = false;

  /// Counts the times [_cancelPending] was set: a schedule clears it only
  /// when no sign-out came while it was being made.
  int _cancelAsks = 0;
  int _generation = 0;
  bool _syncing = false;
  bool _again = false;

  /// The days last read from the calendar in this run: when the calendar
  /// cannot be read, the mornings are planned from them (days they do not
  /// cover get the plain text).
  Map<CalendarDate, String?>? _lastDays;

  ReminderNotifications get _notifications => ref.read(reminderNotificationsProvider);
  ReminderStore get _store => ReminderStore(ref.read(secureKeyValueStoreProvider));

  @override
  ReminderState build() {
    // Only who is signed in matters: a token refresh or a profile change
    // keeps the same user and must not start the reminder again.
    final (userId, signedOut) = ref.watch(
      authStateProvider.select((s) => (s.user?.id, s is Unauthenticated || s is SessionExpired)),
    );
    // A rebuild sees only the latest state (and authStateProvider itself
    // merges quick changes): signed out and straight back in before it runs
    // would be missed. The session tells every change as it happens.
    final session = ref.watch(sessionControllerProvider);
    void heard() {
      final s = session.state;
      if (s is Unauthenticated || s is SessionExpired) {
        _askCancel();
        unawaited(sync());
      }
    }

    session.addListener(heard);
    ref.onDispose(() => session.removeListener(heard));
    ref.watch(userDataReloadsProvider);
    ref.listen(calendarChangesProvider, (_, _) => unawaited(sync()));
    final lifecycle = AppLifecycleListener(onResume: () => unawaited(resumed()));
    ref.onDispose(lifecycle.dispose);
    final generation = ++_generation;
    _userId = userId;
    if (signedOut) _askCancel();
    _lastDays = null;
    if (userId == null) {
      // Through the same queue as scheduling, so that a schedule still being
      // made for this account is removed after it, not half of it.
      if (signedOut) unawaited(sync());
      return ReminderState.idle;
    }
    unawaited(_start(userId, generation));
    return ReminderState.idle;
  }

  bool _current(int generation) => ref.mounted && generation == _generation;

  void _askCancel() {
    _cancelPending = true;
    _cancelAsks++;
  }

  Future<void> _start(String userId, int generation) async {
    final settings = await _store.read(userId);
    final permission = await _permission();
    // Unreadable settings: nothing shown or changed until they can be read
    // (the next return to the app tries again).
    if (!_current(generation) || settings == null) return;
    state = ReminderState(loaded: true, settings: settings, permission: permission);
    await sync();
  }

  Future<ReminderPermission> _permission() async {
    try {
      return await _notifications.allowed() ? ReminderPermission.granted : ReminderPermission.denied;
    } on Object catch (e) {
      AppLog.warn('notification permission unreadable (${e.runtimeType})');
      return ReminderPermission.unknown;
    }
  }

  /// Whether every reminder was removed.
  Future<bool> _cancel() async {
    try {
      await _notifications.cancelAll();
      return true;
    } on Object catch (e) {
      AppLog.warn('reminders not removed (${e.runtimeType})');
      return false;
    }
  }

  /// The app came back: permission may have changed in the phone's settings,
  /// the plan may have changed on another phone, and the 14 days move on.
  Future<void> resumed() async {
    final generation = _generation;
    if (!state.loaded) {
      if (_userId case final userId?) await _start(userId, generation);
      return;
    }
    final permission = await _permission();
    if (!_current(generation)) return;
    if (permission == state.permission && !state.active) return;
    state = state.copyWith(permission: permission);
    await sync();
  }

  /// Schedules the mornings again (or removes them). Calls while one runs
  /// are folded into one more run after it.
  Future<void> sync() async {
    if (_syncing) {
      _again = true;
      return;
    }
    _syncing = true;
    try {
      do {
        _again = false;
        await _syncOnce();
      } while (_again && ref.mounted);
    } finally {
      _syncing = false;
    }
  }

  Future<void> _syncOnce() async {
    if (_cancelPending && await _cancel()) _cancelPending = false;
    final generation = _generation;
    if (_userId == null) return;
    final s = state;
    if (!s.loaded) return;
    if (!s.settings.enabled || s.permission == ReminderPermission.denied) {
      if (await _cancel()) _cancelPending = false;
      return;
    }
    // The permission could not be read: leave the phone's schedule as it is.
    if (!s.active) return;
    final now = ref.read(reminderClockProvider)();
    final time = s.settings.time;
    Map<CalendarDate, String?> days;
    try {
      final (from, to) = reminderRange(now: now, time: time);
      final entries = await ref.read(outfitsRepositoryProvider).calendar(from, to);
      days = {for (final e in entries) e.date: e.outfit.name};
      if (_current(generation)) _lastDays = days;
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('reminder: the calendar was not read: ${f.describe()}');
      if (!_current(generation)) return;
      final last = _lastDays;
      // Nothing read yet in this run: the reminders on the phone stay while
      // they are this account's and for this time.
      if (last == null && !_cancelPending && await _scheduledTime() == time) return;
      // Else plan from the last read, so the 14 days still move on and the
      // reminder still comes.
      days = last ?? const {};
    }
    if (!_current(generation) || state.settings.time != time || !state.active) {
      // The settings or the user changed meanwhile: the next run uses them.
      _again = ref.mounted;
      return;
    }
    final asks = _cancelAsks;
    try {
      await _notifications.replace(planReminders(now: now, time: time, days: days));
      // Everything from before went first, unless a sign-out came meanwhile.
      if (_cancelAsks == asks) _cancelPending = false;
    } on Object catch (e) {
      AppLog.warn('reminders not scheduled (${e.runtimeType})');
    }
  }

  Future<ReminderTime?> _scheduledTime() async {
    try {
      return await _notifications.scheduledTime();
    } on Object catch (e) {
      AppLog.warn('scheduled reminders unreadable (${e.runtimeType})');
      return null;
    }
  }

  Future<void> _save(ReminderSettings settings) async {
    final userId = _userId;
    state = state.copyWith(settings: settings);
    if (userId != null) await _store.save(userId, settings);
  }

  Future<bool> _ask() async {
    try {
      return await _notifications.askPermission();
    } on Object catch (e) {
      AppLog.warn('notification permission not asked (${e.runtimeType})');
      return false;
    }
  }

  /// Home's "Yoqish": asks for permission and turns the reminder on. The
  /// card does not show again. When permission is refused the reminder stays
  /// on but blocked, so Profile says why and opens the phone's settings.
  Future<ReminderEnableResult> enableFromCard() async {
    if (!state.loaded || state.busy) return ReminderEnableResult.none;
    final generation = _generation;
    state = state.copyWith(busy: true);
    final granted = await _ask();
    if (!_current(generation)) return ReminderEnableResult.none;
    state = state.copyWith(busy: false, permission: granted ? ReminderPermission.granted : ReminderPermission.denied);
    await _save(state.settings.copyWith(enabled: true, cardDone: true));
    await sync();
    return granted ? ReminderEnableResult.enabled : ReminderEnableResult.refused;
  }

  /// Home's "Keyinroq": the card does not show again.
  Future<void> dismissCard() async {
    if (!state.loaded) return;
    await _save(state.settings.copyWith(cardDone: true));
  }

  /// Profile's switch. Turning it on asks for permission when the phone has
  /// not given it; when refused it stays on and Profile says why.
  Future<void> setEnabled(bool on) async {
    if (!state.loaded || state.busy) return;
    final generation = _generation;
    if (on && state.permission != ReminderPermission.granted) {
      state = state.copyWith(busy: true);
      final granted = await _ask();
      if (!_current(generation)) return;
      state = state.copyWith(busy: false, permission: granted ? ReminderPermission.granted : ReminderPermission.denied);
    }
    await _save(state.settings.copyWith(enabled: on, cardDone: true));
    await sync();
  }

  /// Profile's time.
  Future<void> setTime(ReminderTime time) async {
    if (!state.loaded || time == state.settings.time) return;
    await _save(state.settings.copyWith(time: time));
    await sync();
  }

  /// The app's page in the phone's settings (permission refused).
  Future<void> openSettings() async {
    try {
      await _notifications.openSettings();
    } on Object catch (e) {
      AppLog.warn('phone settings not opened (${e.runtimeType})');
    }
  }
}

/// The phone's notifications; tests replace them.
final reminderNotificationsProvider = Provider<ReminderNotifications>((ref) => PluginReminderNotifications());

/// The clock the mornings are counted from (phone time); tests replace it.
final reminderClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// The one reminder controller; the app keeps it alive from start
/// (`AtlasApp`), so signing out removes the reminders even when no screen
/// that shows it is open.
final reminderControllerProvider = NotifierProvider<ReminderController, ReminderState>(ReminderController.new);
