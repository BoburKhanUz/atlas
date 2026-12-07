import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_failure.dart';
import '../providers.dart';
import 'auth_messages.dart';

@immutable
class ForgotPasswordState {
  const ForgotPasswordState({this.busy = false, this.sent = false, this.error});

  final bool busy;

  /// The request was accepted (the answer never says whether the account exists).
  final bool sent;

  final String? error;
}

class ForgotPasswordController extends Notifier<ForgotPasswordState> {
  @override
  ForgotPasswordState build() => const ForgotPasswordState();

  /// Asks for a reset link; a failure of any kind becomes [ForgotPasswordState.error].
  Future<void> submit(String email) async {
    if (state.busy) return;
    state = const ForgotPasswordState(busy: true);
    try {
      await ref.read(passwordResetRepositoryProvider).requestLink(email.trim());
      if (ref.mounted) state = const ForgotPasswordState(sent: true);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (ref.mounted) state = ForgotPasswordState(error: authFailureMessage(f));
    }
  }
}
