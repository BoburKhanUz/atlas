import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_policy/providers.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/session/providers.dart';
import '../data/color_profile_repository.dart';
import '../providers.dart';

enum ColorProfileStatus { loading, ready, refreshing, failed }

@immutable
class ColorProfileViewState {
  const ColorProfileViewState({
    this.status = ColorProfileStatus.loading,
    this.current,
    this.failure,
    this.deleting = false,
  });
  final ColorProfileStatus status;

  /// The delete is being sent (the page shows its spinner on the trash).
  final bool deleting;

  /// The server's current colour profile (not analysed / analysed).
  final ColorProfileState? current;
  final ApiFailure? failure;
}

class ColorProfileController extends Notifier<ColorProfileViewState> {
  @override
  ColorProfileViewState build() {
    ref.watch(authStateProvider.select((s) => s.user?.id));
    ref.watch(userDataReloadsProvider); // read again after the maintenance mode
    Future.microtask(_load);
    return const ColorProfileViewState();
  }

  Future<void> refresh() async {
    if (state.status == ColorProfileStatus.loading || state.status == ColorProfileStatus.refreshing) return;
    // A switched-off colour analysis is asked about again on a refresh.
    unawaited(ref.read(featureSwitchesProvider.notifier).recheck());
    state = ColorProfileViewState(
      status: state.current == null ? ColorProfileStatus.loading : ColorProfileStatus.refreshing,
      current: state.current,
    );
    await _load();
  }

  /// Deletes the colour profile on the server; on success the screen shows
  /// "not analysed". A failure keeps the profile shown with the error.
  Future<void> delete() async {
    if (state.status != ColorProfileStatus.ready) return;
    final before = state.current;
    state = ColorProfileViewState(status: ColorProfileStatus.refreshing, current: before, deleting: true);
    try {
      await ref.read(colorProfileRepositoryProvider).delete();
      if (!ref.mounted) return;
      state = const ColorProfileViewState(status: ColorProfileStatus.ready, current: NotAnalysed());
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted) return;
      AppLog.info('colour profile not deleted: ${f.describe()}');
      state = ColorProfileViewState(status: ColorProfileStatus.ready, current: before, failure: f);
    }
  }

  /// The server's current state (after an analysis or a check).
  void replace(ColorProfileState current) =>
      state = ColorProfileViewState(status: ColorProfileStatus.ready, current: current);

  Future<void> _load() async {
    try {
      final c = await ref.read(colorProfileRepositoryProvider).current();
      if (!ref.mounted) return;
      state = ColorProfileViewState(status: ColorProfileStatus.ready, current: c);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted) return;
      AppLog.info('colour profile not loaded: ${f.describe()}');
      state = ColorProfileViewState(
        status: state.current == null ? ColorProfileStatus.failed : ColorProfileStatus.ready,
        current: state.current,
        failure: f,
      );
    }
  }
}
