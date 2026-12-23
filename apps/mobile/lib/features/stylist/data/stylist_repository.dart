import 'package:atlas_api/atlas_api.dart' hide StylistItem;
import 'package:atlas_api/atlas_api.dart' as gen show StylistItem, StylistOutfit;

import '../../../core/network/api_client.dart';
import '../../../core/network/nullable_text.dart';
import '../../../core/weather/domain/weather.dart';
import '../domain/conversation.dart';

/// Limits of `StylistChatRequest`.
abstract final class StylistLimits {
  static const maxMessage = 2000;
  static const maxOccasion = 60;

  /// The text to send (trimmed), or null when it is empty or too long. The
  /// length is counted like the server (UTF-16 code units).
  static String? validMessage(String input) {
    final text = input.trim();
    return text.isEmpty || text.length > maxMessage ? null : text;
  }
}

/// Stylist operations of docs/api/openapi.json. Every method throws
/// `ApiFailure`. [send] is ONE request and is never retried automatically;
/// its Idempotency-Key lets an explicit re-send of the same request return
/// the stored message instead of storing it twice. The server stores the
/// message and answers at once (202); the worker prepares the answer, which
/// [conversation] shows once it is there (docs/plan/B12-2.md).
class StylistRepository {
  StylistRepository(this._client);
  final AtlasApiClient _client;

  Future<SentMessage> send({
    required String message,
    required String idempotencyKey,
    String? conversationId,
    String? occasion,
    WeatherFields? weather,
  }) async {
    final request = StylistChatRequest(
      (b) => b
        ..message = message
        ..conversationId = conversationId
        // The contract names the occasion `event`.
        ..event = occasion
        ..weather = weather == null
            ? null
            : (StylistChatRequestWeatherBuilder()
                ..temperature = weather.temperature
                ..feelsLike = weather.feelsLike
                ..condition = weather.condition
                ..precipitationProbability = weather.precipitationProbability
                ..humidity = weather.humidity
                ..windSpeed = weather.windSpeed
                ..uvIndex = weather.uvIndex),
    );
    final r = await _client.call(
      (api) => api.getStylistApi().stylistChat(stylistChatRequest: request, idempotencyKey: idempotencyKey),
    );
    return _sentOf(r);
  }

  /// Asks again for the answer to the failed message [messageId], the
  /// conversation's last (202).
  Future<SentMessage> retry(String messageId) async {
    final r = await _client.call((api) => api.getStylistApi().retryStylistMessage(id: messageId));
    return _sentOf(r);
  }

  Future<List<ConversationSummary>> conversations() async {
    final r = await _client.call((api) => api.getStylistApi().listConversations());
    return [
      for (final c in r.conversations)
        ConversationSummary(id: c.id, title: c.title.text, lastMessage: c.lastMessage.text, updatedAt: c.updatedAt),
    ];
  }

  Future<Conversation> conversation(String id) async {
    final c = (await _client.call((api) => api.getStylistApi().getConversation(id: id))).conversation;
    return Conversation(
      id: c.id,
      title: c.title,
      messages: [
        for (final m in c.messages)
          ChatMessage(
            id: m.id,
            role: m.role,
            content: m.content,
            createdAt: m.createdAt,
            items: _itemsOf(m.items),
            outfit: _outfitOf(m.outfit),
            replyState: switch (m.replyState) {
              StylistConversationMessageReplyStateEnum.answering => ReplyState.answering,
              StylistConversationMessageReplyStateEnum.answered => ReplyState.answered,
              StylistConversationMessageReplyStateEnum.failed => ReplyState.failed,
              // A state a newer server adds: shown as answered (no polling, no retry).
              _ when m.replyState != null => ReplyState.answered,
              _ => null,
            },
            reported: m.reported,
          ),
      ],
    );
  }

  /// Saves the clothes of the answer [messageId] as an outfit; the outfit's
  /// id (the one saved before, when there is one: the server never copies).
  Future<String> saveOutfit(String messageId) async {
    final r = await _client.call((api) => api.getStylistApi().saveStylistOutfit(id: messageId));
    return r.outfit.id;
  }
}

SentMessage _sentOf(StylistMessageResponse r) => SentMessage(
  conversationId: r.conversationId,
  message: ChatMessage(
    id: r.message.id,
    role: 'user',
    content: r.message.content,
    createdAt: r.message.createdAt,
    replyState: switch (r.message.replyState) {
      StylistReplyState.answering => ReplyState.answering,
      StylistReplyState.failed => ReplyState.failed,
      // Answered, or a state a newer server adds: nothing to wait for.
      _ => ReplyState.answered,
    },
  ),
);

List<StylistItem> _itemsOf(Iterable<gen.StylistItem> items) => [
  for (final i in items)
    StylistItem(
      id: i.id,
      category: i.category,
      subcategory: i.subcategory,
      colors: i.colors.toList(),
      image: switch (i.image) {
        final img? => StylistItemImage(
          id: img.id,
          url: img.url,
          thumbnailUrl: img.thumbnailUrl,
          urlExpiresAt: img.urlExpiresAt,
        ),
        null => null,
      },
    ),
];

AnswerOutfit _outfitOf(gen.StylistOutfit o) => AnswerOutfit(canSave: o.canSave, savedOutfitId: o.savedOutfitId);
