import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/config/app_version.dart';
import '../../core/config/build_info.dart';
import '../../core/logging/app_log.dart';

/// Whether this app is older than the oldest version the server still
/// serves (docs/plan/M7.md, M5.md).
///
/// At start the gate asks the server for that version ([check], GET
/// /api/v1/app/version, which answers every app) and compares it with this
/// app's by the server's rule. Later, any APP_UPDATE_REQUIRED (426) answer
/// of any request ([refusals], reported by the HTTP layer) turns the gate on
/// too, and the gate asks again for the version to show. A failed check
/// (offline, a server error) never blocks.
///
/// Once on, the gate stays on until the app restarts: only an updated app
/// can go on.
class AppUpdateGate extends ChangeNotifier {
  AppUpdateGate({required this._check, required Stream<void> refusals, String currentVersion = atlasAppVersion})
    : _current = AppVersion.tryParse(currentVersion) {
    _refusals = refusals.listen((_) => _onRefusal());
    unawaited(_ask());
  }

  final Future<String?> Function() _check;
  final AppVersion? _current;
  late final StreamSubscription<void> _refusals;
  bool _required = false;
  AppVersion? _minimum;
  bool _asking = false;
  bool _disposed = false;

  /// Show the update screen: the server serves this app no longer.
  bool get updateRequired => _required;

  /// This app's version (x.y.z), for the update screen.
  String? get currentVersion => _current?.toString();

  /// The oldest version served, when the server has said it.
  String? get minimumVersion => _minimum?.toString();

  Future<void> _ask() async {
    if (_asking) return;
    _asking = true;
    try {
      final answer = await _check();
      if (_disposed) return;
      final minimum = answer == null ? null : AppVersion.tryParse(answer);
      if (answer != null && minimum == null) {
        AppLog.warn('the server named a minimum app version that is not a version');
      }
      _minimum = minimum;
      final current = _current;
      if (minimum != null && current != null && current.isOlderThan(minimum)) {
        _require();
      } else if (_required) {
        notifyListeners(); // the version to show arrived
      }
    } on Object catch (error) {
      // Not this gate's to decide: the app goes on, and a 426 still turns
      // the gate on.
      AppLog.info('app version check did not complete (${error.runtimeType})');
    } finally {
      _asking = false;
    }
  }

  void _onRefusal() {
    if (_disposed) return;
    final wasRequired = _required;
    _require();
    if (!wasRequired && _minimum == null) unawaited(_ask());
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
