import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/providers.dart';
import 'data/stylist_repository.dart';
import 'presentation/chat_controller.dart';
import 'presentation/conversation_list_controller.dart';
import 'presentation/stylist_chat_choice.dart';

final stylistRepositoryProvider = Provider<StylistRepository>(
  (ref) => StylistRepository(ref.watch(atlasApiClientProvider)),
);

/// The 50 most recent conversations.
final conversationListProvider = NotifierProvider.autoDispose<ConversationListController, ConversationListState>(
  ConversationListController.new,
);

/// The conversation the Stylist tab shows.
final stylistChatProvider = NotifierProvider.autoDispose<StylistChatChoice, String?>(StylistChatChoice.new);

/// Key of a chat that has no conversation yet; each new one adds its number
/// after a colon (`new:2`), so it never meets the one before it.
const newChatKey = 'new';
bool isNewChatKey(String key) => key == newChatKey || key.startsWith('$newChatKey:');

/// One chat screen: a conversation id, or a new chat's key ([isNewChatKey]).
/// Disposed with its screen — messages are never kept on the device.
final chatControllerProvider = NotifierProvider.autoDispose.family<ChatController, ChatState, String>(
  ChatController.new,
);
