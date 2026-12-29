import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logging/app_log.dart';
import '../network/api_failure.dart';
import 'app_policy.dart';
import 'providers.dart';

/// The sections the owner switched off in the admin panel (P1.4), as the
/// app last learned it: [AppFeatures.defaults] until the server says
/// otherwise (the stylist on; the colour profile and every way to sign in
/// off).
///
/// - Every answer of `GET /api/v1/app/version` updates it (the start check,
///   the maintenance checks): no request of its own.
/// - A FEATURE_DISABLED refusal switches that section off at once.
/// - While a section is off, its screens [recheck] while they show
///   (`FeatureRecheck`) and when they are refreshed, at most every
///   [recheckEvery], so it comes back once the owner switches it on. A
///   screen whose section is on asks nothing: the server's refusal is what
///   tells the app.
/// - The ways to sign in (SMS, e-mail, Telegram) are off until the server
///   says on, so a failed start check hides them too. The screens that offer
///   them [recheckSignIn] when they open and when the app comes back to the
///   front (`SignInWaysRecheck`), under the same throttle and with no timer.
///   With none on, the closed sign-in screen asks by itself.
/// - Whether the server has said anything, and why the last ask failed, is
///   in `featureCheckProvider`.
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
    // Last: whoever learns of an answer finds it in the switches.
    ref.read(featureCheckProvider.notifier).answered();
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

  /// Every way to sign in.
  static const signInWays = [AppFeature.smsSignIn, AppFeature.emailSignIn, AppFeature.telegramSignIn];

  /// Asks the server again while [feature] is off (throttled, for all of
  /// them together: one answer tells about each). A failed check keeps what
  /// the app knows.
  Future<void> recheck(AppFeature feature) async {
    if (!state.isOn(feature)) await _recheck();
  }

  /// The same while one of the [ways] to sign in is off. [now]: the user asked
  /// for it, so it is not held back. Neither is the first ask while the server
  /// has never answered: a refusal alone says nothing about the rest.
  Future<void> recheckSignIn({List<AppFeature> ways = signInWays, bool now = false}) async {
    if (ways.every(state.isOn)) return;
    await _recheck(atOnce: now || ref.read(featureCheckProvider.notifier).neverAsked);
  }

  Future<void> _recheck({bool atOnce = false}) async {
    if (_askedAt != null) return;
    final check = ref.read(featureCheckProvider.notifier);
    final time = _now();
    final last = _learnedAt;
    if (!atOnce && last != null && _within(time, last)) return;
    _askedAt = time;
    _learnedAt = time;
    try {
      // The screens ask while they are built, when no state can change yet.
      await Future<void>.value();
      if (!ref.mounted) return;
      check.asking();
      await ref.read(appPolicyRepositoryProvider).get(); // the answer comes back through [apply]
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('feature switches not checked: ${f.describe()}');
      if (ref.mounted) ref.read(featureCheckProvider.notifier).failed(f);
    } finally {
      _askedAt = null;
    }
  }
}

/// What is known of [FeatureSwitches]: whether the server has ever answered,
/// and why the last recheck failed (null while asking and after an answer).
@immutable
class FeatureCheckState {
  const FeatureCheckState({this.known = false, this.failure});

  final bool known;
  final ApiFailure? failure;
}

/// Kept by [FeatureSwitches]; a screen that has nothing to show without an
/// answer reads it.
class FeatureCheck extends Notifier<FeatureCheckState> {
  @override
  FeatureCheckState build() => const FeatureCheckState();

  bool get neverAsked => !state.known && state.failure == null;

  void asking() => state = FeatureCheckState(known: state.known);
  void answered() => state = const FeatureCheckState(known: true);
  void failed(ApiFailure failure) => state = FeatureCheckState(known: state.known, failure: failure);
}
