import '../../../core/domain/same_list.dart';

/// The state of the answer to a user's message (docs/plan/B12-2.md): the
/// worker prepares it after the message is stored.
enum ReplyState {
  /// The stylist is preparing the answer.
  answering,

  /// The answer follows the message.
  answered,

  /// No answer after the worker's attempts: the day's unit was given back;
  /// "Qayta urinish" asks again while it is the conversation's last message.
  failed,
}

/// One message of a conversation.
class ChatMessage {
  const ChatMessage({
    required this.role,
    required this.content,
    this.id,
    this.createdAt,
    this.items = const [],
    this.outfit = AnswerOutfit.none,
    this.replyState,
    this.reported = false,
  });

  final String? id;

  /// `user` or `assistant` (another role a newer server sends is kept as
  /// it is).
  final String role;
  final String content;
  final DateTime? createdAt;

  /// The wardrobe items an answer names (none for the user's messages).
  final List<StylistItem> items;

  /// Whether an answer's [items] can be saved as an outfit.
  final AnswerOutfit outfit;

  /// A user's message: the state of its answer. Null for the stylist's
  /// answers.
  final ReplyState? replyState;

  /// A stylist answer the user reported ("Shikoyat yuborildi"); never on
  /// the user's own messages.
  final bool reported;

  bool get fromUser => role == 'user';

  /// A stored answer of the stylist: AI-written text the user may report
  /// (not the user's own message, not one being sent).
  bool get reportable => role == 'assistant' && id != null;

  bool get answering => replyState == ReplyState.answering;

  /// This message with [outfit] in place of its own.
  /// An answer that names the user's own items: they are shown under it.
  bool get showsClothes => role == 'assistant' && id != null && items.isNotEmpty;

  ChatMessage withOutfit(AnswerOutfit outfit) => ChatMessage(
    role: role,
    content: content,
    id: id,
    createdAt: createdAt,
    items: items,
    outfit: outfit,
    replyState: replyState,
    reported: reported,
  );

  /// This message marked as reported by the user.
  ChatMessage withReported() => ChatMessage(
    role: role,
    content: content,
    id: id,
    createdAt: createdAt,
    items: items,
    outfit: outfit,
    replyState: replyState,
    reported: true,
  );

  @override
  bool operator ==(Object other) =>
      other is ChatMessage &&
      other.id == id &&
      other.role == role &&
      other.content == content &&
      other.createdAt == createdAt &&
      sameList(other.items, items) &&
      other.outfit == outfit &&
      other.replyState == replyState &&
      other.reported == reported;

  @override
  int get hashCode => Object.hash(id, role, content, createdAt, Object.hashAll(items), outfit, replyState, reported);

  /// Never prints the content.
  @override
  String toString() => 'ChatMessage($role${replyState == null ? '' : ', ${replyState!.name}'})';
}

/// A conversation in the list (its last message, not all of them).
class ConversationSummary {
  const ConversationSummary({
    required this.id,
    required this.title,
    required this.lastMessage,
    required this.updatedAt,
  });
  final String id;
  final String? title;
  final String? lastMessage;
  final DateTime updatedAt;

  @override
  bool operator ==(Object other) =>
      other is ConversationSummary &&
      other.id == id &&
      other.title == title &&
      other.lastMessage == lastMessage &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(id, title, lastMessage, updatedAt);

  @override
  String toString() => 'ConversationSummary';
}

/// One conversation with its messages, oldest first.
class Conversation {
  const Conversation({required this.id, required this.title, required this.messages});
  final String id;
  final String? title;
  final List<ChatMessage> messages;

  @override
  bool operator ==(Object other) =>
      other is Conversation && other.id == id && other.title == title && sameList(other.messages, messages);

  @override
  int get hashCode => Object.hash(id, title, Object.hashAll(messages));

  @override
  String toString() => 'Conversation($id)';
}

/// A message the server accepted (`POST /stylist/chat` or its retry, 202):
/// the conversation it is in and the message as stored, its answer being
/// prepared.
class SentMessage {
  const SentMessage({required this.conversationId, required this.message});

  final String conversationId;
  final ChatMessage message;

  @override
  bool operator ==(Object other) =>
      other is SentMessage && other.conversationId == conversationId && other.message == message;

  @override
  int get hashCode => Object.hash(conversationId, message);

  @override
  String toString() => 'SentMessage($conversationId, $message)';
}

/// A stored image of a wardrobe item an answer names, with signed URLs that
/// stop working at [urlExpiresAt].
class StylistItemImage {
  const StylistItemImage({required this.id, required this.url, required this.thumbnailUrl, required this.urlExpiresAt});

  final String id;

  /// The display rendition.
  final String url;

  /// The 400 px rendition, when there is one.
  final String? thumbnailUrl;
  final DateTime urlExpiresAt;

  @override
  bool operator ==(Object other) =>
      other is StylistItemImage &&
      other.id == id &&
      other.url == url &&
      other.thumbnailUrl == thumbnailUrl &&
      other.urlExpiresAt == urlExpiresAt;

  @override
  int get hashCode => Object.hash(id, url, thumbnailUrl, urlExpiresAt);

  /// Never prints the signed URLs.
  @override
  String toString() => 'StylistItemImage($id)';
}

/// A wardrobe item a stylist answer names, in the order the answer first
/// used it.
class StylistItem {
  const StylistItem({
    required this.id,
    required this.category,
    required this.subcategory,
    required this.colors,
    required this.image,
  });

  final String id;
  final String category;
  final String? subcategory;
  final List<String> colors;

  /// The item's primary image; null when it has none.
  final StylistItemImage? image;

  @override
  bool operator ==(Object other) =>
      other is StylistItem &&
      other.id == id &&
      other.category == category &&
      other.subcategory == subcategory &&
      sameList(other.colors, colors) &&
      other.image == image;

  @override
  int get hashCode => Object.hash(id, category, subcategory, Object.hashAll(colors), image);

  @override
  String toString() => 'StylistItem($id)';
}

/// Whether an answer's items can be saved as an outfit.
class AnswerOutfit {
  const AnswerOutfit({required this.canSave, this.savedOutfitId});

  /// Nothing to save (a message of the user's, an answer without clothes).
  static const none = AnswerOutfit(canSave: false);

  /// The items make one outfit and it is not saved.
  final bool canSave;

  /// The outfit saved from this answer while it exists and is saved.
  final String? savedOutfitId;

  bool get saved => savedOutfitId != null;

  @override
  bool operator ==(Object other) =>
      other is AnswerOutfit && other.canSave == canSave && other.savedOutfitId == savedOutfitId;

  @override
  int get hashCode => Object.hash(canSave, savedOutfitId);

  @override
  String toString() => 'AnswerOutfit($canSave, ${savedOutfitId != null})';
}
