import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_policy/app_policy.dart';
import '../../../core/app_policy/providers.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/session/providers.dart';
import '../../../core/session/session_controller.dart' show SignInRefused;

@immutable
class DemoSignInState {
  const DemoSignInState({this.busy = false, this.error});

  final bool busy;

  /// Why the last try failed, in the app's language; null when it did not.
  final String? error;
}

/// A store reviewer's sign-in to a demo account
/// (docs/plan/RV-store-reviewers.md). Where the reviewer goes next is the
/// router's, as for every sign-in.
class DemoSignIn extends Notifier<DemoSignInState> {
  @override
  DemoSignInState build() => const DemoSignInState();

  Future<void> signIn({required String email, required String password}) async {
    if (state.busy) return;
    state = const DemoSignInState(busy: true);
    String? error;
    try {
      await ref.read(sessionControllerProvider).signInToDemo(email: email.trim(), password: password);
    } on SignInRefused catch (e) {
      // Nothing was sent: that session decides where the router goes.
      AppLog.info('demo sign-in not sent: ${e.reason}');
    } catch (e, stack) {
      final f = failureOf(e, stack);
      AppLog.info('demo sign-in failed: ${f.describe()}');
      if (!ref.mounted) return;
      final code = f is ApiHttpFailure ? f.code : null;
      if (code == ApiErrorCode.featureDisabled) {
        // The screen leaves, and says so.
        ref.read(featureSwitchesProvider.notifier).switchedOff(AppFeature.demoSignIn);
      } else {
        error = code == ApiErrorCode.unauthorized ? AppStrings.current.demoSignInWrong : f.userMessage;
      }
    }
    if (ref.mounted) state = DemoSignInState(error: error);
  }
}
