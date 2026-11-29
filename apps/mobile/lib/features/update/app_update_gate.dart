import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/logging/app_log.dart';

/// Whether this app is older than the oldest version the server still
/// serves (docs/plan/M7.md). The server decides: it answers such an app
/// APP_UPDATE_REQUIRED (426) on every request it checks, and the HTTP layer
/// reports each such answer ([refusals]).
///
/// At start the gate asks once ([check], GET /api/v1/app/version), so an
/// old app finds out before the user does anything; a refused check
/// reports itself like any other request. A failed check (offline, a server
/// error) never blocks: the next answer that says so does.
///
/// Once on, the gate stays on until the app restarts: only an updated app
/// can go on.
class AppUpdateGate extends ChangeNotifier {
  AppUpdateGate({required Future<void> Function() check, required Stream<void> refusals}) {
    _refusals = refusals.listen((_) => _require());
    unawaited(_check(check));
  }

  late final StreamSubscription<void> _refusals;
  bool _required = false;
  bool _disposed = false;

  /// Show the update screen: the server serves this app no longer.
  bool get updateRequired => _required;

  Future<void> _check(Future<void> Function() check) async {
    try {
      await check();
    } on Object catch (error) {
      // APP_UPDATE_REQUIRED arrives through [refusals]; anything else is
      // not this gate's to decide.
      AppLog.info('app version check did not complete (${error.runtimeType})');
    }
  }

  void _require() {
    if (_disposed || _required) return;
    _required = true;
    AppLog.warn('this app version is no longer served: showing the update screen');
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_refusals.cancel());
    super.dispose();
  }
}
