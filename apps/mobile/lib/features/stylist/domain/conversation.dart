import '../../../core/domain/same_list.dart';

/// One message of a conversation.
class ChatMessage {
  const ChatMessage({required this.role, required this.content, this.id, this.createdAt});

  final String? id;

  /// `user` or `assistant` (another role a newer server sends is kept as
  /// it is).
  final String role;
  final String content;
  final DateTime? createdAt;

  bool get fromUser => role == 'user';

  @override
  bool operator ==(Object other) =>
      other is ChatMessage &&
      other.id == id &&
      other.role == role &&
      other.content == content &&
      other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(id, role, content, createdAt);

  /// Never prints the content.
  @override
  String toString() => 'ChatMessage($role)';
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

/// The stylist's answer to one message.
class StylistReply {
  const StylistReply({required this.conversationId, required this.assistantMessage, required this.contextSummary});

  /// The conversation the message and the answer were stored in.
  final String conversationId;
  final String assistantMessage;
  final StylistContextSummary contextSummary;

  @override
  bool operator ==(Object other) =>
      other is StylistReply &&
      other.conversationId == conversationId &&
      other.assistantMessage == assistantMessage &&
      other.contextSummary == contextSummary;

  @override
  int get hashCode => Object.hash(conversationId, assistantMessage, contextSummary);

  /// Never prints the answer.
  @override
  String toString() => 'StylistReply($conversationId)';
}

/// What the server gave the stylist for an answer.
class StylistContextSummary {
  const StylistContextSummary({
    required this.wardrobeItemCount,
    required this.weatherProvided,
    required this.occasionProvided,
  });

  /// Wardrobe items given to the stylist (at most 40).
  final int wardrobeItemCount;
  final bool weatherProvided;
  final bool occasionProvided;

  @override
  bool operator ==(Object other) =>
      other is StylistContextSummary &&
      other.wardrobeItemCount == wardrobeItemCount &&
      other.weatherProvided == weatherProvided &&
      other.occasionProvided == occasionProvided;

  @override
  int get hashCode => Object.hash(wardrobeItemCount, weatherProvided, occasionProvided);

  @override
  String toString() => 'StylistContextSummary($wardrobeItemCount, $weatherProvided, $occasionProvided)';
}
