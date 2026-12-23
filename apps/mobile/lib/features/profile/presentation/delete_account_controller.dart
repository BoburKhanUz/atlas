import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/session/account_maybe_deleted.dart';
import '../../../core/session/local_user_data.dart';
import '../../../core/session/providers.dart';
import '../../../core/text/uzbek_text.dart';
import '../providers.dart';

/// What the user must type to confirm.
String get deleteConfirmationWord => AppStrings.current.deleteConfirmWord;

enum DeletePhase {
  idle,
  deleting,

  /// Confirmed (200, or 404 = already gone): local data cleared, signed out.
  deleted,

  /// The server answered with an error: nothing was deleted.
  failed,

  /// The answer was lost: the account may or may not be deleted. Only an
  /// explicit "Tekshirish" (DELETE again: 404 confirms) resolves it.
  unknown,
}

@immutable
class DeleteAccountState {
  const DeleteAccountState({this.phase = DeletePhase.idle, this.failure, this.checking = false});
  final DeletePhase phase;
  final ApiFailure? failure;

  /// [DeletePhase.deleting], and the [DeletePhase.deleted] it leads to, for
  /// "Tekshirish" after a lost answer, not for the first delete (the page
  /// keeps the lost-answer card meanwhile).
  final bool checking;
}

/// DELETE /api/v1/account — immediate and irreversible. One request per
/// explicit action; the network layer re-sends it only after answers that
/// deleted nothing (503 SESSION_BUSY, or a 401 before the session was renewed).
/// Success is claimed only after the
/// server confirms (200 or 404).
class DeleteAccountController extends Notifier<DeleteAccountState> {
  @override
  DeleteAccountState build() => const DeleteAccountState();

  /// Case, surrounding spaces and the apostrophe a keyboard produces (', ’,
  /// ʻ …) do not matter.
  static bool confirmationMatches(String typed) => matchesUzbekWord(typed, deleteConfirmationWord);

  /// The first delete (needs the typed confirmation) or "Tekshirish" after
  /// an unknown outcome.
  Future<void> delete({String typed = ''}) async {
    if (state.phase == DeletePhase.deleting || state.phase == DeletePhase.deleted) return;
    final checking = state.phase == DeletePhase.unknown;
    if (!checking && !confirmationMatches(typed)) return;
    final userId = ref.read(authStateProvider).user?.id;
    if (userId == null) return;
    state = DeleteAccountState(phase: DeletePhase.deleting, checking: checking);
    // The page can close while the DELETE is in flight (a maintenance or
    // update screen replaces it): the answer must still clear this user's
    // data and end the session, so the controller stays alive until then.
    final keep = ref.keepAlive();
    try {
      await _send(userId);
    } finally {
      if (ref.mounted) keep.close();
    }
  }

  Future<void> _send(String userId) async {
    try {
      await ref.read(accountRepositoryProvider).delete();
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('account deletion: ${f.describe()}');
      if (f is ApiHttpFailure && f.code == ApiErrorCode.notFound) {
        await _confirmed(userId); // already gone = deleted
        return;
      }
      if (f.isAccountBlocked) {
        // An admin blocked the account: it exists and nothing was deleted.
        // The session ended; the sign-in screen says so, with the contacts.
        if (ref.mounted) state = DeleteAccountState(phase: DeletePhase.failed, failure: f);
        return;
      }
      if (f is SessionEndedFailure) {
        // The session cannot be renewed — after a lost answer this can mean
        // the deletion went through (it deletes every session). Nothing
        // is claimed and no local data is removed; the sign-in screen says
        // the account may have been deleted.
        ref.read(accountMaybeDeletedProvider.notifier).mark();
        if (ref.mounted) state = DeleteAccountState(phase: DeletePhase.unknown, failure: f);
        return;
      }
      if (!ref.mounted) return;
      // Busy and maintenance are answered before anything is deleted, so a
      // first try is a definite "not deleted"; after a lost answer they say
      // nothing about that one.
      final untouched =
          f is ApiHttpFailure && (f.code == ApiErrorCode.sessionBusy || f.code == ApiErrorCode.maintenance);
      final definite = f is ApiHttpFailure && (f.statusCode < 500 || (untouched && !state.checking));
      state = DeleteAccountState(phase: definite ? DeletePhase.failed : DeletePhase.unknown, failure: f);
      return;
    }
    await _confirmed(userId);
  }

  /// Local clean-up of THIS user only, then sign-out without /auth/logout.
  Future<void> _confirmed(String userId) async {
    final kv = ref.read(secureKeyValueStoreProvider);
    final session = ref.read(sessionControllerProvider);
    await LocalUserData.clear(kv, userId);
    // The decoded pictures go with the sign-out below (signedOutCleanupProvider).
    if (ref.mounted) state = DeleteAccountState(phase: DeletePhase.deleted, checking: state.checking);
    await session.endAfterAccountDeletion();
  }
}
