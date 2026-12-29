import 'dart:async';

import 'package:flutter/foundation.dart';

import '../logging/app_log.dart';
import '../session/auth_state.dart';
import '../session/session_controller.dart';

/// What the account's birth date says (`ageStatus` of GET /api/v1/auth/me).
enum AgeStatus {
  /// An adult's (or a server from before the rule).
  ok,

  /// The account has none (made by phone, or before the rule): the consent
  /// step asks for it.
  missing,

  /// Of someone under 18: the account can only be signed out of or deleted.
  underAge,
}

/// The account as the server sees it at sign-in.
@immutable
class AccountStanding {
  const AccountStanding({required this.consentRequired, this.age = AgeStatus.ok});

  /// Nothing else works until the consent step is passed.
  final bool consentRequired;
  final AgeStatus age;
}

/// Whether the signed-in user must accept changed legal texts first.
enum ConsentStatus {
  /// No session (the auth state decides everything).
  none,

  /// Signed in just now; asking the server (splash). A session restored on
  /// a cold start skips this: the check runs in the background.
  checking,

  /// Show the consent screen: the server refuses everything else.
  required,

  /// Go on to the app.
  notRequired,
}

/// Decides, once per signed-in user, whether the consent step comes before
/// the app (`consentRequired` of GET /api/v1/auth/me): the privacy policy or
/// the terms changed, or the account has no birth date or one under 18. A
/// failed check (offline, timeout) lets the user in: the server refuses every
/// request until the step is passed, and any such refusal ([refusals], from
/// the HTTP layer) turns the gate on.
///
/// After an explicit sign-in the splash waits for the check. A session
/// restored on a cold start goes straight in and is checked in the
/// background, so opening the app never waits on the network.
class ConsentGate extends ChangeNotifier {
  ConsentGate({
    required this._session,
    required this._standing,
    required Stream<void> refusals,
    this.checkTimeout = const Duration(seconds: 6),
  }) {
    _session.addListener(_onSession);
    _refusals = refusals.listen((_) => _onRefusal());
    _onSession();
  }

  final SessionController _session;
  final Future<AccountStanding> Function() _standing;
  late final StreamSubscription<void> _refusals;
  final Duration checkTimeout;

  ConsentStatus _status = ConsentStatus.none;
  String? _userId;
  AuthState? _previous;
  int _check = 0;
  bool _disposed = false;

  ConsentStatus get status => _status;

  /// What the consent screen asks for: the birth date too, or nothing at
  /// all for someone under 18. [AgeStatus.ok] until the server has said.
  AgeStatus get age => _age;
  AgeStatus _age = AgeStatus.ok;

  void _set(ConsentStatus next) {
    if (_disposed || next == _status) return;
    _status = next;
    notifyListeners();
  }

  void _setAge(AgeStatus next) {
    if (_disposed || next == _age) return;
    _age = next;
    notifyListeners();
  }

  bool get _signedIn => _session.state is Authenticated || _session.state is Refreshing;

  void _onSession() {
    final state = _session.state;
    final restored = _previous is AuthRestoring;
    _previous = state;
    final user = state.hasSession ? state.user : null;
    if (user == null) {
      _userId = null;
      _check++;
      _age = AgeStatus.ok;
      _set(ConsentStatus.none);
      return;
    }
    if (user.id == _userId) return;
    _userId = user.id;
    _age = AgeStatus.ok;
    final check = ++_check;
    _set(restored ? ConsentStatus.notRequired : ConsentStatus.checking);
    unawaited(_decide(check));
  }

  Future<void> _decide(int check) async {
    final standing = await _ask();
    if (check != _check || !_signedIn) return;
    if (standing != null) _setAge(standing.age);
    _set(standing?.consentRequired ?? false ? ConsentStatus.required : ConsentStatus.notRequired);
  }

  Future<AccountStanding?> _ask() async {
    try {
      return await _standing().timeout(checkTimeout);
    } on Object catch (e) {
      AppLog.info('consent check skipped (${e.runtimeType})');
      return null;
    }
  }

  void _onRefusal() {
    if (_userId == null || !_signedIn) return;
    // Refusals come in groups (every request of a screen): one look at why.
    final known = _status == ConsentStatus.required;
    if (!known) _check++;
    _set(ConsentStatus.required);
    if (!known) unawaited(recheckAge());
  }

  /// Asks again what the birth date says, while the consent step is shown:
  /// a refusal does not say why, and the acceptance itself can be refused
  /// for a date the app did not know was missing.
  Future<void> recheckAge() async {
    final check = _check;
    final standing = await _ask();
    if (standing == null || check != _check || !_signedIn) return;
    _setAge(standing.age);
  }

  /// The current texts were accepted (POST /api/v1/legal/consent succeeded,
  /// which it does only for an adult's birth date).
  void markAccepted() {
    if (_userId == null) return;
    _check++;
    _age = AgeStatus.ok;
    _set(ConsentStatus.notRequired);
  }

  @override
  void dispose() {
    _disposed = true;
    _session.removeListener(_onSession);
    unawaited(_refusals.cancel());
    super.dispose();
  }
}
