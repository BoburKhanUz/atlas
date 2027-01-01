import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_log.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../providers.dart';

/// The checks the app deletes without being asked, by id: one whose photo was
/// not a clear garment, once its page closes, and one the server made of a
/// photo whose sending the user stopped. No list shows them. It outlives the
/// pages: the deletion ends after they close.
class DiscardedChecks extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  /// Deletes [id]. When that fails the lists show it again: its photo is
  /// still on the server (which removes it after a week).
  Future<void> discard(String id) async {
    if (!ref.mounted || state.contains(id)) return;
    state = {...state, id};
    try {
      await ref.read(purchaseCheckRepositoryProvider).delete(id);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (f is ApiHttpFailure && f.code == ApiErrorCode.notFound) return; // already gone
      AppLog.info('purchase check not discarded: ${f.describe()}');
      if (ref.mounted) state = {...state}..remove(id);
    }
  }
}
