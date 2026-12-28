import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logging/app_log.dart';
import 'app_policy.dart';
import 'providers.dart';

/// The sections the owner switched off in the admin panel (P1.4), as the
/// app last learned it: [AppFeatures.defaults] until the server says
/// otherwise (the stylist on, the colour profile and SMS sign-in off).
///
/// - Every answer of `GET /api/v1/app/version` updates it (the start check,
///   the maintenance checks): no request of its own.
/// - A FEATURE_DISABLED refusal switches that section off at once.
/// - While a section is off, its screens [recheck] while they show
///   (`FeatureRecheck`) and when they are refreshed, at most every
///   [recheckEvery], so it comes back once the owner switches it on. A
///   screen whose section is on asks nothing: the server's refusal is what
///   tells the app.
/// - SMS sign-in is never rechecked: it is hidden while off, so no screen
///   waits for it; the next answer of the version check brings it back.
class FeatureSwitches extends Notifier<AppFeatures> {
  static const recheckEvery = Duration(seconds: 30);

  DateTime? _learnedAt;

  /// When the running [recheck] asked; null when none runs.
  DateTime? _askedAt;

  /// When each section was last refused FEATURE_DISABLED.
  final _refusedAt = <AppFeature, DateTime>{};

  DateTime _now() => ref.read(featureSwitchesClockProvider)();

  @override
  AppFeatures build() => AppFeatures.defaults;

  bool isOn(AppFeature feature) => state.isOn(feature);

  /// What the server answered. An answer that says "on" within
  /// [recheckEvery] of a refusal may be older than the refusal (a check
  /// already on its way, or a server that has not picked the switch up yet,
  /// which takes up to 15 s): that section stays off until the next check.
  /// An answer to a running [recheck] counts as learned when it asked, so
  /// the next check is due [recheckEvery] after the last one started.
  void apply(AppFeatures features) {
    final now = _now();
    _learnedAt = _askedAt ?? now;
    var next = features;
    for (final MapEntry(key: feature, value: at) in _refusedAt.entries) {
      if (_within(now, at)) next = next.without(feature);
    }
    if (next != state) state = next;
  }

  /// Less than [recheckEvery] after [then]. A device clock set back before
  /// [then] does not count as within: nothing waits for the clock to catch
  /// up.
  static bool _within(DateTime now, DateTime then) {
    final gap = now.difference(then);
    return !gap.isNegative && gap < recheckEvery;
  }

  /// The server refused [feature] with FEATURE_DISABLED.
  void switchedOff(AppFeature feature) {
    final now = _now();
    _learnedAt = now;
    _refusedAt[feature] = now;
    state = state.without(feature);
  }

  /// Asks the server again while [feature] is off (throttled, for all of
  /// them together: one answer tells about each). A failed check keeps what
  /// the app knows.
  Future<void> recheck(AppFeature feature) async {
    if (state.isOn(feature) || _askedAt != null) return;
    final now = _now();
    final last = _learnedAt;
    if (last != null && _within(now, last)) return;
    _askedAt = now;
    _learnedAt = now;
    try {
      await ref.read(appPolicyRepositoryProvider).get(); // the answer comes back through [apply]
    } catch (error) {
      AppLog.info('feature switches not checked (${error.runtimeType})');
    } finally {
      _askedAt = null;
    }
  }
}
