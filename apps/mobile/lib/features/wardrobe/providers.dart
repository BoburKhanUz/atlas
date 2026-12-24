import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_failure.dart';
import '../../core/network/providers.dart';
import '../../core/session/providers.dart';
import '../../core/subscription/providers.dart';
import 'data/background_remover.dart';
import 'data/pending_upload_store.dart';
import 'data/wardrobe_repository.dart';
import 'domain/wardrobe_item.dart';
import 'domain/wardrobe_stats.dart';
import 'presentation/add_item_controller.dart';
import 'presentation/batch_add_controller.dart';
import 'presentation/edit_item_controller.dart';
import 'presentation/item_delete_controller.dart';
import 'presentation/item_image_refresh_controller.dart';
import 'presentation/uploads_controller.dart';
import 'presentation/wardrobe_list_controller.dart';

final wardrobeRepositoryProvider = Provider<WardrobeRepository>(
  (ref) => WardrobeRepository(ref.watch(atlasApiClientProvider)),
);

final backgroundRemoverProvider = Provider<BackgroundRemover>((ref) => const PlatformBackgroundRemover());

/// Waits used by the upload flow (IDEMPOTENCY_IN_PROGRESS); tests replace it.
final uploadSleepProvider = Provider<Future<void> Function(Duration)>((ref) => Future<void>.delayed);

final wardrobeListProvider = NotifierProvider<WardrobeListController, WardrobeListState>(WardrobeListController.new);

/// The user's uploads that are not items yet, read again while one is
/// analysing (docs/plan/B12.md).
final uploadsProvider = NotifierProvider<UploadsController, UploadsState>(UploadsController.new);

/// One add-item flow; disposed when its screen closes (bytes are dropped).
final addItemControllerProvider = NotifierProvider.autoDispose<AddItemController, AddItemState>(AddItemController.new);

/// Several gallery photos sent one after another (docs/plan/R1.md).
final batchAddProvider = NotifierProvider.autoDispose<BatchAddController, BatchAddState>(BatchAddController.new);

/// Interrupted-upload records (secure storage, per user, no image data).
final pendingUploadStoreProvider = Provider<PendingUploadStore>(
  (ref) => PendingUploadStore(ref.watch(secureKeyValueStoreProvider)),
);

/// When this app process started (to tell a record left by an earlier run).
final processStartedAtProvider = Provider<DateTime>((ref) => DateTime.now().toUtc());

/// One item, always read from the server (fresh signed URLs), for its page. No automatic retry: the page shows a failure at
/// once with its own "Qayta urinish" (a deleted item never comes back, and
/// background attempts would keep the page loading for half a minute).
final wardrobeItemProvider = FutureProvider.autoDispose.family<WardrobeItem, String>(
  (ref, id) => ref.watch(wardrobeRepositoryProvider).get(id),
  retry: (_, _) => null,
);

/// The wardrobe statistics, read afresh each time their page opens (they
/// change with every added or deleted item). No automatic retry: the page
/// shows a failure at once with its own "Qayta urinish". A failure that is
/// not an [ApiFailure] is logged and reported (failureOf).
final wardrobeStatsProvider = FutureProvider.autoDispose<WardrobeStatistics>((ref) async {
  final repository = ref.watch(wardrobeRepositoryProvider);
  // The balance refused as Premium-only is read again once Premium is on (B11).
  refreshWhenPremiumGained(ref, ref.invalidateSelf);
  try {
    return await repository.stats();
  } catch (error, stack) {
    throw failureOf(error, stack);
  }
}, retry: (_, _) => null);

/// An upload left unfinished by an EARLIER run of the app (the bytes are
/// gone; only the duplicate-safe record remains). Null when there is none.
final interruptedUploadProvider = FutureProvider.autoDispose<PendingUpload?>((ref) async {
  final userId = ref.watch(authStateProvider.select((s) => s.user?.id));
  if (userId == null) return null;
  final record = await ref.watch(pendingUploadStoreProvider).read(userId);
  if (record == null || !record.createdAt.isBefore(ref.watch(processStartedAtProvider))) return null;
  return record;
});

/// The interrupted-upload notice was dismissed (this app session only).
final interruptedNoticeDismissedProvider = NotifierProvider<InterruptedNoticeDismissed, bool>(
  InterruptedNoticeDismissed.new,
);

class InterruptedNoticeDismissed extends Notifier<bool> {
  @override
  bool build() {
    ref.watch(authStateProvider.select((s) => s.user?.id));
    return false;
  }

  void dismiss() => state = true;
}

/// The attribute editor of one item; disposed with its screen (unsaved edits
/// never outlive it).
final editItemControllerProvider = NotifierProvider.autoDispose.family<EditItemController, EditState, String>(
  EditItemController.new,
);

/// The delete of one item from its page; disposed with the page, but kept
/// while a delete runs (the list must still drop the item).
final itemDeleteControllerProvider = NotifierProvider.autoDispose.family<ItemDeleteController, ItemDeleteState, String>(
  ItemDeleteController.new,
);

/// The expired-photo reload of one item's page; disposed with the page.
final itemImageRefreshProvider = NotifierProvider.autoDispose.family<ItemImageRefreshController, void, String>(
  ItemImageRefreshController.new,
);
