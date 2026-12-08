import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_log.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../providers.dart';

enum ItemDeleteStatus {
  /// Nothing asked yet (or the confirmation is still open).
  idle,

  /// DELETE sent, no answer yet.
  deleting,

  /// Deleted, or already gone on the server; the list no longer holds it.
  deleted,

  /// Not deleted ([ItemDeleteState.failure] says why); the user may try again.
  failed,
}

@immutable
class ItemDeleteState {
  const ItemDeleteState({this.status = ItemDeleteStatus.idle, this.failure});

  final ItemDeleteStatus status;

  /// Why the last delete failed (only with [ItemDeleteStatus.failed]).
  final ApiFailure? failure;

  /// The item is being deleted or is gone: it is no longer edited or deleted.
  bool get busy => status == ItemDeleteStatus.deleting || status == ItemDeleteStatus.deleted;
}

/// Deletes one item after the user confirmed it on its page. A 404
/// NOT_FOUND counts as deleted (already gone on the server: the outcome the
/// user wanted). Never retried automatically; 401 goes through the session
/// layer.
class ItemDeleteController extends Notifier<ItemDeleteState> {
  ItemDeleteController(this.id);
  final String id;

  @override
  ItemDeleteState build() => const ItemDeleteState();

  /// Sends the DELETE and returns the outcome (deleted, or failed with its
  /// failure). Returns null when nothing was done: a delete is already
  /// running or the item is gone (a second tap), or this notifier was
  /// disposed before the answer came.
  Future<ItemDeleteState?> delete() async {
    if (state.busy) return null;
    state = const ItemDeleteState(status: ItemDeleteStatus.deleting);
    // The page may close while the delete runs: the list must still drop
    // the item when it succeeds, so this notifier stays until the answer.
    final keep = ref.keepAlive();
    try {
      var next = const ItemDeleteState(status: ItemDeleteStatus.deleted);
      try {
        await ref.read(wardrobeRepositoryProvider).delete(id);
      } catch (error, stack) {
        final f = failureOf(error, stack);
        // Already gone on the server: the outcome the user wanted.
        final gone = f is ApiHttpFailure && f.code == ApiErrorCode.notFound;
        if (!gone) {
          AppLog.info('item not deleted: ${f.describe()}');
          next = ItemDeleteState(status: ItemDeleteStatus.failed, failure: f);
        }
      }
      if (!ref.mounted) return null;
      if (next.status == ItemDeleteStatus.deleted) ref.read(wardrobeListProvider.notifier).remove(id);
      state = next;
      return next;
    } finally {
      if (ref.mounted) keep.close();
    }
  }
}
