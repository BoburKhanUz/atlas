import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_policy/app_policy.dart';
import '../core/app_policy/providers.dart';
import '../features/auth/providers.dart';
import '../features/update/providers.dart';

/// The sign-in screen a signed-out user meets first (R3).
enum SignInEntry {
  /// Not known yet: the start check has not answered (the splash waits).
  pending,

  /// The phone number: SMS sign-in is on.
  phone,

  /// The e-mail address: SMS sign-in is off, e-mail sign-in is on.
  email,

  /// Telegram alone is on.
  telegram,

  /// A sign-in through Telegram is under way (the phone ended the app while
  /// Telegram was in front): its step.
  telegramAttempt,

  /// None is on, or the server has not said: the closed screen, which
  /// asks it again.
  none,
}

/// Which sign-in screen comes first: the phone number while SMS sign-in is on,
/// otherwise the e-mail address while the server can mail codes, otherwise
/// Telegram; a sign-in through Telegram that is under way ([telegramWaiting])
/// goes on before any of them while Telegram is on. It waits for the start
/// check ([firstCheck]: the version check, which also brings the switches, and
/// the read of such a sign-in) at most [maxWait]; with no answer by then, or
/// an error, no way to sign in is known ([SignInEntry.none]). Notifies once
/// the wait ends and whenever [featuresChanged] says the switches changed, so
/// the router looks again (it moves nobody who is already typing on a sign-in
/// page).
class SignInEntryGate extends ChangeNotifier {
  SignInEntryGate({
    required Future<void> firstCheck,
    required this._features,
    this._telegramWaiting = _noneWaiting,
    Duration wait = maxWait,
  }) {
    _timer = Timer(wait, _decide);
    unawaited(firstCheck.then((_) => _decide(), onError: (Object _) => _decide()));
  }

  static const maxWait = Duration(seconds: 3);

  final AppFeatures Function() _features;
  final bool Function() _telegramWaiting;
  static bool _noneWaiting() => false;

  late final Timer _timer;
  bool _decided = false;
  bool _disposed = false;

  SignInEntry get entry => !_decided
      ? SignInEntry.pending
      : switch (_features()) {
          AppFeatures(telegramSignIn: true) when _telegramWaiting() => SignInEntry.telegramAttempt,
          AppFeatures(smsSignIn: true) => SignInEntry.phone,
          AppFeatures(emailSignIn: true) => SignInEntry.email,
          AppFeatures(telegramSignIn: true) => SignInEntry.telegram,
          _ => SignInEntry.none,
        };

  void _decide() {
    _timer.cancel();
    if (_disposed || _decided) return;
    _decided = true;
    notifyListeners();
  }

  /// The switches changed (the version check answered again, or a refusal).
  void featuresChanged() {
    if (_decided && !_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer.cancel();
    super.dispose();
  }
}

final signInEntryGateProvider = Provider<SignInEntryGate>((ref) {
  final gate = SignInEntryGate(
    firstCheck: Future.wait([
      ref.watch(appUpdateGateProvider).firstCheck,
      ref.read(telegramSignInProvider.notifier).restored,
    ]),
    features: () => ref.read(featureSwitchesProvider),
    telegramWaiting: () => ref.read(telegramSignInProvider).attempt != null,
  );
  ref.listen(featureSwitchesProvider, (_, _) => gate.featuresChanged());
  ref.onDispose(gate.dispose);
  return gate;
});
