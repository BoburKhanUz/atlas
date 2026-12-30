import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/session/providers.dart';
import '../providers.dart';
import 'conversation_list_controller.dart';

/// The conversation the Stylist tab shows: an id, the key of a new chat, or
/// null until the list of conversations is read. The latest one at first; it
/// then stays until the user picks another, whatever happens to the list.
class StylistChatChoice extends Notifier<String?> {
  int _started = 0;

  @override
  String? build() {
    // Another user's conversation is never kept.
    ref.watch(authStateProvider.select((s) => s.user?.id));
    ref.listen(conversationListProvider, (_, list) => state ??= _latest(list));
    return _latest(ref.read(conversationListProvider));
  }

  String? _latest(ConversationListState list) => switch (list.status) {
    ConversationListStatus.loading || ConversationListStatus.failed => null,
    _ => list.conversations.firstOrNull?.id ?? _newKey(),
  };

  String _newKey() => '$newChatKey:${++_started}';

  /// Shows the conversation [id].
  void open(String id) => state = id;

  /// Shows an empty chat; the conversation is made by its first message.
  void startNew() => state = _newKey();
}
