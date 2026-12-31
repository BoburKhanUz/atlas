import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_log.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/foreground_poll.dart';
import '../../../core/session/providers.dart';
import '../domain/purchase_check.dart';
import '../providers.dart';

/// "Oxirgi tekshiruvlar" and how many checks are left today. Read when the
/// page opens and again after every change; while a listed check is
/// analysing, read after growing waits. A failed repeat keeps what is shown.
class RecentChecksController extends AsyncNotifier<RecentChecks> {
  static const firstWait = Duration(seconds: 3);
  static const lastWait = Duration(seconds: 30);

  late final _poll = ForegroundPoll(first: firstWait, last: lastWait, read: () => unawaited(refresh()));

  /// Counts the reads and changes: an answer older than the latest is not
  /// applied.
  int _version = 0;

  @override
  Future<RecentChecks> build() async {
    ref.watch(authStateProvider.select((s) => s.user?.id));
    ref.watch(userDataReloadsProvider); // read again after the maintenance mode
    _poll.stop();
    _version++;
    ref.onDispose(_poll.stop);
    try {
      final recent = await ref.read(purchaseCheckRepositoryProvider).list();
      if (ref.mounted) _schedule(recent);
      return recent;
    } catch (error, stack) {
      throw failureOf(error, stack);
    }
  }

  Future<void> refresh() async {
    _poll.cancel();
    final version = ++_version;
    try {
      final recent = await ref.read(purchaseCheckRepositoryProvider).list();
      if (!ref.mounted || version != _version) return;
      state = AsyncData(recent);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted || version != _version) return;
      AppLog.info('recent checks not read: ${f.describe()}');
      if (!state.hasValue) state = AsyncError(f, stack);
    }
    if (state.value case final recent?) _schedule(recent);
  }

  void _schedule(RecentChecks recent) {
    if (recent.checks.any((c) => c.state == CheckState.analysing)) {
      _poll.next();
    } else {
      _poll.stop();
    }
  }
}
