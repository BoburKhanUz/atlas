import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/session/providers.dart';
import '../../../core/session/session_controller.dart' show SignInRefused;
import 'auth_messages.dart';

/// The sign-in form's outcome. Whether a sign-in is running is the session's
/// state (`Authenticating`), not this one's.
@immutable
class LoginState {
  const LoginState({this.error, this.blocked = false});

  /// Why the last sign-in failed; null before one or while one runs.
  final String? error;

  /// [error] is a refusal because the account is blocked: the notice shows
  /// the support contacts (docs/plan/B8.md, D5).
  final bool blocked;
}

class LoginController extends Notifier<LoginState> {
  @override
  LoginState build() => const LoginState();

  /// Signs in. The router leaves the screen when the session becomes
  /// authenticated; a failure of any kind becomes [LoginState.error].
  Future<void> submit({required String email, required String password}) async {
    state = const LoginState();
    try {
      await ref.read(sessionControllerProvider).login(email: email.trim(), password: password);
    } on SignInRefused {
      // A sign-in is already running.
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted) return;
      state = LoginState(error: authFailureMessage(f), blocked: f.isAccountBlocked);
    }
  }
}
