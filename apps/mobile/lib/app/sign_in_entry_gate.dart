import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_policy/app_policy.dart';
import '../core/app_policy/providers.dart';
import '../features/update/providers.dart';

/// The sign-in screen a signed-out user meets first (R3).
enum SignInEntry {
  /// Not known yet: the start check has not answered (the splash waits).
  pending,

  /// The phone number: SMS sign-in is on.
  phone,

  /// The e-mail address: only e-mail sign-in is on.
  email,

  /// Neither is on, or the server has not said: the closed screen, which
  /// asks it again.
  none,
}

/// Which sign-in screen comes first: the phone number while SMS sign-in is on,
/// otherwise the e-mail address while the server can mail codes. It waits for
/// the start check ([firstCheck]: the version check, which also brings the
/// switches) at most [maxWait]; with no answer by then, or an error, no way to
/// sign in is known ([SignInEntry.none]). Notifies once the wait ends and
/// whenever [featuresChanged] says the switches changed, so the router looks
/// again (it moves nobody who is already typing on a sign-in page).
class SignInEntryGate extends ChangeNotifier {
  SignInEntryGate({required Future<void> firstCheck, required this._features, Duration wait = maxWait}) {
    _timer = Timer(wait, _decide);
    unawaited(firstCheck.then((_) => _decide(), onError: (Object _) => _decide()));
  }

  static const maxWait = Duration(seconds: 3);

  final AppFeatures Function() _features;
  late final Timer _timer;
  bool _decided = false;
  bool _disposed = false;

  SignInEntry get entry => !_decided
      ? SignInEntry.pending
      : switch (_features()) {
          AppFeatures(smsSignIn: true) => SignInEntry.phone,
          AppFeatures(emailSignIn: true) => SignInEntry.email,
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
    firstCheck: ref.watch(appUpdateGateProvider).firstCheck,
    features: () => ref.read(featureSwitchesProvider),
  );
  ref.listen(featureSwitchesProvider, (_, _) => gate.featuresChanged());
  ref.onDispose(gate.dispose);
  return gate;
});
