import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_log.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/failure_words.dart';
import '../providers.dart';

@immutable
class PasswordChangeState {
  const PasswordChangeState({
    this.busy = false,
    this.error,
    this.currentPasswordError,
    this.newPasswordError,
    this.done = false,
  });

  /// The change is being sent.
  final bool busy;

  /// Why the change failed, above the fields (no network, too many tries).
  final String? error;

  /// The server's refusal of the present password ("Hozirgi parol
  /// noto‘g‘ri."), under its field.
  final String? currentPasswordError;

  /// The server's refusal of the new password, under its field.
  final String? newPasswordError;

  /// The password is changed; this session stays signed in.
  final bool done;
}

/// Changing the password while signed in (B9): the present password and
/// the new one. The server signs out the account's other devices and keeps
/// this one.
class PasswordChangeController extends Notifier<PasswordChangeState> {
  @override
  PasswordChangeState build() => const PasswordChangeState();

  Future<void> submit({required String currentPassword, required String newPassword}) async {
    if (state.busy || state.done) return;
    state = const PasswordChangeState(busy: true);
    try {
      await ref
          .read(passwordChangeRepositoryProvider)
          .change(currentPassword: currentPassword, newPassword: newPassword);
      if (ref.mounted) state = const PasswordChangeState(done: true);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('password not changed: ${f.runtimeType}${f is ApiHttpFailure ? ' ${f.code.wire}' : ''}');
      if (!ref.mounted) return;
      state = _failed(f);
    }
  }

  static PasswordChangeState _failed(ApiFailure f) {
    if (f case ApiHttpFailure(code: ApiErrorCode.validationError || ApiErrorCode.badRequest, :final fieldErrors)) {
      String? on(String path) => fieldErrors.where((e) => e.path == path).firstOrNull?.message;
      final current = on('currentPassword');
      final next = on('newPassword');
      if (current != null || next != null) {
        return PasswordChangeState(currentPasswordError: current, newPasswordError: next);
      }
      return PasswordChangeState(error: fieldErrors.firstOrNull?.message ?? f.userMessage);
    }
    return PasswordChangeState(error: f.tooManyTriesMessage ?? f.userMessage);
  }

  /// The user typed in the present password: its refusal no longer applies.
  void currentPasswordEdited() {
    final s = state;
    if (s.currentPasswordError != null) {
      state = PasswordChangeState(error: s.error, newPasswordError: s.newPasswordError);
    }
  }

  /// The user typed in the new password: its refusal no longer applies.
  void newPasswordEdited() {
    final s = state;
    if (s.newPasswordError != null) {
      state = PasswordChangeState(error: s.error, currentPasswordError: s.currentPasswordError);
    }
  }
}
