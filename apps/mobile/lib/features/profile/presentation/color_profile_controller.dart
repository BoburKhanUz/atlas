import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_policy/app_policy.dart';
import '../../../core/app_policy/providers.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/session/providers.dart';
import '../../../core/subscription/providers.dart';
import '../domain/color_profile.dart';
import '../providers.dart';

enum ColorProfileStatus { loading, ready, refreshing, failed }

@immutable
class ColorProfileViewState {
  const ColorProfileViewState({
    this.status = ColorProfileStatus.loading,
    this.current,
    this.failure,
    this.deleting = false,
    this.lock,
  });
  final ColorProfileStatus status;

  /// The delete is being sent (the page shows its spinner on the trash).
  final bool deleting;

  /// The server's current colour profile (not analysed / analysed).
  final ColorProfileState? current;
  final ApiFailure? failure;

  /// The colour profile is Premium-only for this user (B11): the server's
  /// PREMIUM_REQUIRED. [current] is then null; the profile can still be
  /// deleted, and a refresh reads it again.
  final ApiFailure? lock;
}

/// While the colour profile is switched off ([AppFeature.colorProfile])
/// nothing of it is read or kept: the state is ready with nothing current.
/// Deleting an earlier profile works all the same.
class ColorProfileController extends Notifier<ColorProfileViewState> {
  /// The analyses (by `analyzedAt`) reported from this run of the app: a
  /// read the server answered before a report was stored still shows the
  /// mark.
  final _reported = <DateTime>{};

  /// The user whose delete is being sent; the page keeps saying so when
  /// [build] runs again meanwhile (switched off or on).
  String? _deletingFor;

  /// Goes up whenever what is being read no longer counts (a new [build],
  /// a delete): a read that began before it must not show its answer.
  int _generation = 0;

  @override
  ColorProfileViewState build() {
    _generation++;
    final user = ref.watch(authStateProvider.select((s) => s.user?.id));
    ref.watch(userDataReloadsProvider); // read again after the maintenance mode
    // A profile refused as Premium-only is read again once Premium is on (B11).
    refreshWhenPremiumGained(ref, () => unawaited(refresh()));
    final on = ref.watch(featureSwitchesProvider.select((f) => f.colorProfile));
    if (_deletingFor != null && _deletingFor == user) return _sending;
    _deletingFor = null;
    if (!on) return _off;
    Future.microtask(_load);
    return const ColorProfileViewState();
  }

  static const _off = ColorProfileViewState(status: ColorProfileStatus.ready);
  static const _sending = ColorProfileViewState(status: ColorProfileStatus.refreshing, deleting: true);

  bool get _on => ref.read(featureSwitchesProvider).colorProfile;

  Future<void> refresh() async {
    if (state.status == ColorProfileStatus.loading || state.status == ColorProfileStatus.refreshing) return;
    if (!_on) {
      // Asked about again on a refresh; switched on, [build] reads it.
      unawaited(ref.read(featureSwitchesProvider.notifier).recheck(AppFeature.colorProfile));
      return;
    }
    state = ColorProfileViewState(
      status: state.current == null && state.lock == null ? ColorProfileStatus.loading : ColorProfileStatus.refreshing,
      current: state.current,
      lock: state.lock,
    );
    await _load();
  }

  /// The server refused a colour analysis as Premium-only: the page says so
  /// instead of offering the analysis again.
  void locked(ApiFailure lock) {
    if (_on) state = ColorProfileViewState(status: ColorProfileStatus.ready, lock: lock);
  }

  /// Deletes the colour profile on the server; on success the screen shows
  /// "not analysed" (or still the lock: a Premium-only profile can be
  /// deleted, not analysed again). A failure keeps the page with the error.
  Future<void> delete() async {
    if (state.status != ColorProfileStatus.ready) return;
    final before = state.current;
    final lock = state.lock;
    final user = ref.read(authStateProvider).user?.id;
    final wasOn = _on;
    _deletingFor = user;
    _generation++;
    state = ColorProfileViewState(status: ColorProfileStatus.refreshing, current: before, deleting: true, lock: lock);
    try {
      await ref.read(colorProfileRepositoryProvider).delete();
      if (!ref.mounted || _deletingFor != user) return; // another account now
      _deletingFor = null;
      state = ColorProfileViewState(
        status: ColorProfileStatus.ready,
        current: lock == null && _on ? const NotAnalysed() : null,
        lock: lock,
      );
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted || _deletingFor != user) return;
      _deletingFor = null;
      AppLog.info('colour profile not deleted: ${f.describe()}');
      if (!wasOn && _on) {
        // Switched on meanwhile: nothing was read yet; the retry reads it.
        state = ColorProfileViewState(status: ColorProfileStatus.failed, failure: f);
        return;
      }
      // Marked again: a report may have been sent while it ran.
      state = ColorProfileViewState(
        status: ColorProfileStatus.ready,
        current: _on ? _marked(before) : null,
        failure: f,
        lock: _on ? lock : null,
      );
    }
  }

  /// The server's current state (after an analysis or a check).
  void replace(ColorProfileState current) {
    if (_on) state = ColorProfileViewState(status: ColorProfileStatus.ready, current: _marked(current));
  }

  /// The user reported the result analysed at [analyzedAt] ("Shikoyat
  /// yuborildi"): the mark shows while that result is the current one.
  void reported(DateTime analyzedAt) {
    _reported.add(analyzedAt);
    final s = state;
    state = ColorProfileViewState(
      status: s.status,
      current: _marked(s.current),
      failure: s.failure,
      deleting: s.deleting,
      lock: s.lock,
    );
  }

  /// A report found the result gone or replaced (NOT_FOUND: deleted or
  /// analysed again, for example on another phone): it is read again.
  Future<void> reportGone() => refresh();

  /// [current] with the analysis reported here marked.
  ColorProfileState? _marked(ColorProfileState? current) => switch (current) {
    Analysed(:final profile, :final disclaimer) when !profile.reported && _reported.contains(profile.analyzedAt) =>
      Analysed(profile.withReported(), disclaimer),
    _ => current,
  };

  Future<void> _load() async {
    if (!ref.mounted || !_on || _deletingFor != null) return; // changed before the read began
    final generation = _generation;
    try {
      final c = await ref.read(colorProfileRepositoryProvider).current();
      if (!ref.mounted || !_on || generation != _generation) return;
      state = ColorProfileViewState(status: ColorProfileStatus.ready, current: _marked(c));
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted || !_on || generation != _generation) return;
      AppLog.info('colour profile not loaded: ${f.describe()}');
      if (f case ApiHttpFailure(code: ApiErrorCode.featureDisabled)) {
        // Switched off since the app last asked: [build] runs again.
        ref.read(featureSwitchesProvider.notifier).switchedOff(AppFeature.colorProfile);
        return;
      }
      if (f.needsPremium) {
        // Premium-only for this user (B11): the profile is not shown.
        state = ColorProfileViewState(status: ColorProfileStatus.ready, lock: f);
        return;
      }
      state = ColorProfileViewState(
        status: state.current == null && state.lock == null ? ColorProfileStatus.failed : ColorProfileStatus.ready,
        current: state.current,
        failure: f,
        lock: state.lock,
      );
    }
  }
}
