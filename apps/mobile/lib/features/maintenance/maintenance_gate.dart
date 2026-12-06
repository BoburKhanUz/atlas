import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/app_policy/app_policy.dart';
import '../../core/logging/app_log.dart';

/// What a check of the maintenance mode found.
enum MaintenanceCheck {
  /// The mode is over: the app goes on.
  ended,

  /// Still on.
  ongoing,

  /// The server could not be asked (offline, an error): nothing changes.
  failed,
}

/// Whether the owner's maintenance mode keeps this app waiting
/// (docs/plan/P0-app-policy.md).
///
/// The gate turns on at the first MAINTENANCE (503) answer of any request
/// ([refusals], reported by the HTTP layer), then reads the mode's message
/// and expected end from the server ([check], GET /api/v1/app/version,
/// which maintenance never refuses). While on, it asks again on each
/// [checkNow] (the maintenance screen: every minute and on its button); it
/// turns off as soon as the server says the mode is over. The session is
/// never touched.
class MaintenanceGate extends ChangeNotifier {
  MaintenanceGate({required this._check, required Stream<void> refusals}) {
    _refusals = refusals.listen((_) => _onRefusal());
  }

  final Future<AppMaintenanceState> Function() _check;
  late final StreamSubscription<void> _refusals;
  bool _active = false;
  String? _message;
  DateTime? _endsAt;
  Future<MaintenanceCheck>? _checking;
  bool _disposed = false;

  /// Show the maintenance screen.
  bool get active => _active;

  /// The owner's message, when the server has sent one.
  String? get message => _message;

  /// When the owner expects the mode to end (UTC), when set.
  DateTime? get endsAt => _endsAt;

  /// A check is running (the screen's button shows it).
  bool get checking => _checking != null;

  void _onRefusal() {
    if (_disposed || _active) return;
    _active = true;
    AppLog.warn('the server is in maintenance: showing the maintenance screen');
    notifyListeners();
    unawaited(checkNow());
  }

  /// Asks the server now; a check already running is shared.
  Future<MaintenanceCheck> checkNow() {
    if (!_active || _disposed) return Future.value(MaintenanceCheck.ended);
    final running = _checking;
    if (running != null) return running;
    final next = _checking = _ask();
    notifyListeners(); // checking
    return next;
  }

  Future<MaintenanceCheck> _ask() async {
    MaintenanceCheck result;
    try {
      final state = await _check();
      if (_disposed) return MaintenanceCheck.ended;
      if (state.active) {
        _message = state.message;
        _endsAt = state.endsAt;
        result = MaintenanceCheck.ongoing;
      } else {
        _end();
        result = MaintenanceCheck.ended;
      }
    } on Object catch (error) {
      // Offline or a server error: the screen stays and the next check
      // tries again.
      AppLog.info('maintenance check did not complete (${error.runtimeType})');
      result = MaintenanceCheck.failed;
    }
    _checking = null;
    if (!_disposed) notifyListeners();
    return result;
  }

  void _end() {
    _active = false;
    _message = null;
    _endsAt = null;
    AppLog.info('the maintenance is over');
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_refusals.cancel());
    super.dispose();
  }
}
