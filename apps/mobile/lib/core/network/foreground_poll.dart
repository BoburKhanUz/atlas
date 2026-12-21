import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener, AppLifecycleState, WidgetsBinding;

/// Reads the server again after growing waits while the app is in front,
/// for work the server finishes in the background (an answer, a photo's
/// analysis). The waits double from [first] to [last], then stay at [last].
/// While the app is not in front (hidden, paused) nothing is read; a read
/// that fell due meanwhile runs at once on return, and the waits start again
/// from [first].
///
/// The owner calls [next] after each read while it still waits for the
/// server, and [stop] once it does not (or when it is disposed).
class ForegroundPoll {
  ForegroundPoll({required this.first, required this.last, required this.read});

  final Duration first;
  final Duration last;

  /// One read; it calls [next] or [stop] when done.
  final void Function() read;

  Timer? _timer;
  late Duration _wait = first;

  /// Listens to the app's state only while reads are due.
  AppLifecycleListener? _lifecycle;

  /// The app is not in front: no reads.
  var _background = false;

  /// A read fell due while the app was not in front: read on return.
  var _due = false;

  /// The next read, after the current wait (which then grows); while the
  /// app is not in front, once it is back.
  void next() {
    _timer?.cancel();
    _timer = null;
    if (_lifecycle == null) {
      _lifecycle = AppLifecycleListener(onStateChange: _changed);
      // The listener hears changes only from now on: start from where the app is.
      _background = _away(WidgetsBinding.instance.lifecycleState);
    }
    if (_background) {
      _due = true;
      return;
    }
    _timer = Timer(_wait, () {
      _timer = null;
      read();
    });
    final doubled = _wait * 2;
    _wait = doubled > last ? last : doubled;
  }

  /// The waits start again from [first] (a new request was accepted).
  void restart() => _wait = first;

  /// The read that is due does not run (one starts now instead and calls
  /// [next] or [stop] when done).
  void cancel() {
    _timer?.cancel();
    _timer = null;
    _due = false;
  }

  /// No more reads; the next [next] starts from [first].
  void stop() {
    _timer?.cancel();
    _timer = null;
    _wait = first;
    _due = false;
    _background = false;
    _lifecycle?.dispose();
    _lifecycle = null;
  }

  static bool _away(AppLifecycleState? s) => switch (s) {
    AppLifecycleState.hidden || AppLifecycleState.paused || AppLifecycleState.detached => true,
    _ => false,
  };

  void _changed(AppLifecycleState s) {
    if (s == AppLifecycleState.inactive) return;
    if (_away(s)) {
      _background = true;
      if (_timer == null) return;
      _timer!.cancel();
      _timer = null;
      _due = true;
      return;
    }
    _background = false;
    if (!_due) return;
    _due = false;
    _wait = first;
    read();
  }
}
