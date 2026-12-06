import 'dart:async';

import 'package:flutter/foundation.dart';

import 'app_update_gate.dart';
import 'data/update_later_store.dart';

/// Whether to offer the released version (docs/plan/P0-app-policy.md,
/// decision 4): the gate's [AppUpdateGate.availableVersion], unless the user
/// put that version off ("Keyinroq") less than [quietFor] ago, or already
/// went to the store while the app runs. The offer never blocks the app.
class OptionalUpdateOffer extends ChangeNotifier {
  OptionalUpdateOffer({required this._gate, required this._store, required this._clock}) {
    _gate.addListener(_changed);
    unawaited(_load());
  }

  static const quietFor = Duration(days: 3);

  final AppUpdateGate _gate;
  final UpdateLaterStore _store;
  final DateTime Function() _clock;
  ({String version, DateTime at})? _later;
  bool _loaded = false;
  bool _handled = false;
  bool _disposed = false;

  /// The version to offer now, or null.
  String? get offeredVersion {
    final version = _gate.availableVersion;
    if (!_loaded || _handled || version == null) return null;
    final later = _later;
    if (later != null && later.version == version && _clock().toUtc().isBefore(later.at.add(quietFor))) return null;
    return version;
  }

  Future<void> _load() async {
    final later = await _store.read();
    if (_disposed) return;
    _later ??= later;
    _loaded = true;
    _changed();
  }

  /// "Keyinroq": hide this version for [quietFor].
  Future<void> later() async {
    final version = _gate.availableVersion;
    if (version == null) return;
    final at = _clock().toUtc();
    _later = (version: version, at: at);
    _changed();
    await _store.save(version, at);
  }

  /// The user went to the store: not offered again while the app runs.
  void handled() {
    _handled = true;
    _changed();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _gate.removeListener(_changed);
    super.dispose();
  }
}
