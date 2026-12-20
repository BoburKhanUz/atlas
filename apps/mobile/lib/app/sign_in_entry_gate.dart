import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_policy/providers.dart';
import '../features/update/providers.dart';

/// The sign-in screen a signed-out user meets first (R3).
enum SignInEntry {
  /// Not known yet: the start check has not answered (the splash waits).
  pending,

  /// The e-mail sign-in.
  email,

  /// The phone screen: the owner's switch "SMS orqali kirish" is on.
  phone,
}

/// Which sign-in screen comes first: the phone screen while SMS sign-in is
/// on ([smsOn]), otherwise the e-mail sign-in. It waits for the start check
/// ([firstCheck]: the version check, which also brings the switches) at
/// most [maxWait]; with no answer by then, or an error, the switches stay as
/// the app knows them (SMS off). Notifies once the wait ends and whenever
/// [featuresChanged] says the switches changed, so the router looks again
/// (it moves nobody who is already on a sign-in page).
class SignInEntryGate extends ChangeNotifier {
  SignInEntryGate({required Future<void> firstCheck, required this._smsOn, Duration wait = maxWait}) {
    _timer = Timer(wait, _decide);
    unawaited(firstCheck.then((_) => _decide(), onError: (Object _) => _decide()));
  }

  static const maxWait = Duration(seconds: 3);

  final bool Function() _smsOn;
  late final Timer _timer;
  bool _decided = false;
  bool _disposed = false;

  SignInEntry get entry => !_decided
      ? SignInEntry.pending
      : _smsOn()
      ? SignInEntry.phone
      : SignInEntry.email;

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
    smsOn: () => ref.read(phoneSignInFirstProvider),
  );
  ref.listen(phoneSignInFirstProvider, (_, _) => gate.featuresChanged());
  ref.onDispose(gate.dispose);
  return gate;
});
