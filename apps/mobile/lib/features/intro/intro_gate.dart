import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/logging/app_log.dart';
import '../../core/session/session_controller.dart';
import '../../core/session/token_store.dart';

/// Whether this install still has to show the intro slides (docs/plan/M5.md).
enum IntroStatus {
  /// Reading the marker (a moment at start).
  checking,

  /// Not seen yet: a signed-out user sees the slides first.
  required,

  /// Seen, skipped, or not a new user.
  seen,
}

/// Remembers, per install, that the intro slides were seen. A user who is
/// signed in (an installed app updated to this version, or a sign-in) is
/// not new, so that counts as seen too. The marker lives in the app's
/// secure key-value store, which is not backed up and is emptied on a
/// reinstall (on the iPhone by `core/session/fresh_install.dart`): a
/// reinstall shows the slides again.
class IntroGate extends ChangeNotifier {
  IntroGate({required this._store, required this._session}) {
    _session.addListener(_onSession);
    unawaited(_load());
  }

  static const storageKey = 'atlas.intro.v1';
  static const _seen = 'seen';

  final SecureKeyValueStore _store;
  final SessionController _session;
  IntroStatus _status = IntroStatus.checking;
  bool _disposed = false;

  IntroStatus get status => _status;

  Future<void> _load() async {
    String? raw;
    try {
      raw = await _store.read(storageKey).timeout(const Duration(seconds: 5));
    } on Object catch (e) {
      // Unreadable: show the slides; seeing them twice is harmless.
      AppLog.warn('intro marker unreadable (${e.runtimeType})');
    }
    if (_disposed || _status == IntroStatus.seen) return;
    _set(raw == _seen ? IntroStatus.seen : IntroStatus.required);
    _onSession();
  }

  void _onSession() {
    if (_session.state.hasSession && _status != IntroStatus.seen) unawaited(complete());
  }

  /// The slides were finished or skipped (or the user is not new).
  Future<void> complete() async {
    _set(IntroStatus.seen);
    try {
      await _store.write(storageKey, _seen).timeout(const Duration(seconds: 5));
    } on Object catch (e) {
      AppLog.warn('intro marker not saved (${e.runtimeType})');
    }
  }

  void _set(IntroStatus next) {
    if (_disposed || next == _status) return;
    _status = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _session.removeListener(_onSession);
    super.dispose();
  }
}
