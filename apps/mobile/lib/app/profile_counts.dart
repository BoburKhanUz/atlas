import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/outfits/presentation/outfit_list_controller.dart';
import '../features/outfits/providers.dart';
import '../features/profile/domain/profile_counts.dart';
import '../features/stylist/presentation/conversation_list_controller.dart';
import '../features/stylist/providers.dart';
import '../features/wardrobe/providers.dart';

// Profile shows numbers that belong to three other features. The app layer
// composes the features, so it reads them here and Profile imports none of
// them.

/// Profile's numbers: the wardrobe's overview, the saved outfits and the
/// conversations, each a dash while its list loads or after it failed.
final profileCountsProvider = Provider<ProfileCounts>((ref) {
  final wardrobe = ref.watch(wardrobeListProvider.select((s) => s.overview));
  final saved = ref.watch(outfitListProvider(true));
  final chats = ref.watch(conversationListProvider);
  final savedKnown = saved.status != OutfitListStatus.loading && saved.status != OutfitListStatus.failed;
  final chatsKnown = chats.status != ConversationListStatus.loading && chats.status != ConversationListStatus.failed;
  return ProfileCounts(
    clothes: wardrobe == null ? const ProfileCount.unknown() : ProfileCount(wardrobe.count, more: wardrobe.more),
    savedOutfits: savedKnown ? ProfileCount.ofServerList(saved.outfits.length) : const ProfileCount.unknown(),
    conversations: chatsKnown ? ProfileCount.ofServerList(chats.conversations.length) : const ProfileCount.unknown(),
  );
});

/// Loads the three lists behind [profileCountsProvider] again (Profile's
/// pull to refresh), so one that failed is tried again.
final refreshProfileCountsProvider = Provider<Future<void> Function()>(
  (ref) =>
      () => Future.wait([
        ref.read(wardrobeListProvider.notifier).refresh(),
        ref.read(outfitListProvider(true).notifier).refresh(),
        ref.read(conversationListProvider.notifier).refresh(),
      ]),
);
