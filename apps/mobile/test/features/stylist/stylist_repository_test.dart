import 'dart:convert';

import 'package:atlas_mobile/features/stylist/data/stylist_repository.dart';
import 'package:atlas_mobile/features/stylist/domain/conversation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'stylist_fixtures.dart';

/// The stylist repository maps the API's bodies to the stylist domain
/// models. Expected values are written out by hand from the bodies here.
void main() {
  late SessionHarness h;
  late StylistRepository repo;

  setUp(() async {
    h = SessionHarness(stored: pair(1));
    await h.session.restore();
    repo = StylistRepository(h.client);
  });

  group('send', () {
    test('the message as the server stored it, its conversation and the request sent', () async {
      h.backend.script(P.chat, [
        JsonReply(202, {
          'conversationId': 'c7',
          'message': {
            'id': 'u7',
            'content': 'Nima kiyay?',
            'createdAt': '2026-10-05T10:09:00.000Z',
            'replyState': 'answering',
          },
        }),
      ]);
      final sent = await repo.send(
        message: 'Nima kiyay?',
        idempotencyKey: 'key-1',
        conversationId: 'c7',
        occasion: 'work',
        weather: (
          temperature: 9,
          feelsLike: 6.5,
          condition: 'cloudy',
          precipitationProbability: 30,
          humidity: 70,
          windSpeed: 11,
          uvIndex: 2,
        ),
      );
      expect(
        sent,
        SentMessage(
          conversationId: 'c7',
          message: ChatMessage(
            id: 'u7',
            role: 'user',
            content: 'Nima kiyay?',
            createdAt: DateTime.utc(2026, 10, 5, 10, 9),
            replyState: ReplyState.answering,
          ),
        ),
      );
      final request = h.backend.to(P.chat).single;
      expect(request.header('Idempotency-Key'), 'key-1');
      expect(jsonDecode(request.bodyText), {
        'message': 'Nima kiyay?',
        'conversationId': 'c7',
        'event': 'work',
        'weather': {
          'temperature': 9,
          'feelsLike': 6.5,
          'condition': 'cloudy',
          'precipitationProbability': 30,
          'humidity': 70,
          'windSpeed': 11,
          'uvIndex': 2,
        },
      });
    });

    test('nothing optional sent', () async {
      h.backend.script(P.chat, [JsonReply(202, sentJson('c1', content: 'Salom'))]);
      expect((await repo.send(message: 'Salom', idempotencyKey: 'key-2')).conversationId, 'c1');
      expect(jsonDecode(h.backend.to(P.chat).single.bodyText), {'message': 'Salom'});
    });

    for (final (wire, state) in [
      ('answering', ReplyState.answering),
      ('answered', ReplyState.answered),
      ('failed', ReplyState.failed),
      ('thinking', ReplyState.answered),
    ]) {
      test('a replay gives the message in its current state: $wire', () async {
        h.backend.script(P.chat, [JsonReply(202, sentJson('c1', replyState: wire))]);
        expect((await repo.send(message: 'Nima kiyay?', idempotencyKey: 'k')).message.replyState, state);
      });
    }
  });

  test('retry: posts to the message\'s route and gives it back answering', () async {
    h.backend.script(P.retry('u3'), [JsonReply(202, sentJson('c1', messageId: 'u3'))]);
    final sent = await repo.retry('u3');
    expect(sent.conversationId, 'c1');
    expect(sent.message.id, 'u3');
    expect(sent.message.replyState, ReplyState.answering);
    final request = h.backend.to(P.retry('u3')).single;
    expect(request.method, 'POST');
    expect(request.bodyText, isEmpty);
  });

  test('conversations: every field, and nulls', () async {
    h.backend.script(P.conversations, [
      JsonReply(200, {
        'conversations': [
          {
            'id': 'c2',
            'title': 'Bugun ishga',
            'lastMessage': 'Oq ko‘ylak kiying.',
            'lastRole': 'assistant',
            'updatedAt': '2026-10-05T10:05:00.000Z',
          },
          {'id': 'c1', 'title': null, 'lastMessage': null, 'lastRole': null, 'updatedAt': '2026-10-04T09:00:00.000Z'},
        ],
      }),
    ]);
    expect(await repo.conversations(), [
      ConversationSummary(
        id: 'c2',
        title: 'Bugun ishga',
        lastMessage: 'Oq ko‘ylak kiying.',
        updatedAt: DateTime.utc(2026, 10, 5, 10, 5),
      ),
      ConversationSummary(id: 'c1', title: null, lastMessage: null, updatedAt: DateTime.utc(2026, 10, 4, 9)),
    ]);
  });

  test('one conversation: its messages in order; a role from a newer server is kept as it is', () async {
    h.backend.script('${P.conversations}/c2', [
      JsonReply(200, {
        'conversation': {
          'id': 'c2',
          'title': 'Bugun ishga',
          'createdAt': '2026-10-05T10:00:00.000Z',
          'updatedAt': '2026-10-05T10:05:00.000Z',
          'messages': [
            {
              'id': 'm1',
              'role': 'user',
              'content': 'Nima kiyay?',
              'items': <Object>[],
              'outfit': {'canSave': false, 'savedOutfitId': null},
              'createdAt': '2026-10-05T10:00:00.000Z',
              'replyState': 'answered',
              'reported': false,
            },
            {
              'id': 'm2',
              'role': 'assistant',
              'content': 'Oq ko‘ylak.',
              'items': <Object>[],
              'outfit': {'canSave': false, 'savedOutfitId': null},
              'createdAt': '2026-10-05T10:01:00.000Z',
              'replyState': null,
              'reported': true,
            },
            {
              'id': 'm3',
              'role': 'system',
              'content': 'Eslatma.',
              'items': <Object>[],
              'outfit': {'canSave': false, 'savedOutfitId': null},
              'createdAt': '2026-10-05T10:02:00.000Z',
              'replyState': null,
              'reported': false,
            },
          ],
        },
      }),
    ]);
    final c = await repo.conversation('c2');
    expect(
      c,
      Conversation(
        id: 'c2',
        title: 'Bugun ishga',
        messages: [
          ChatMessage(
            id: 'm1',
            role: 'user',
            content: 'Nima kiyay?',
            createdAt: DateTime.utc(2026, 10, 5, 10),
            replyState: ReplyState.answered,
          ),
          // The answer the user reported keeps its mark.
          ChatMessage(
            id: 'm2',
            role: 'assistant',
            content: 'Oq ko‘ylak.',
            createdAt: DateTime.utc(2026, 10, 5, 10, 1),
            reported: true,
          ),
          ChatMessage(id: 'm3', role: 'system', content: 'Eslatma.', createdAt: DateTime.utc(2026, 10, 5, 10, 2)),
        ],
      ),
    );
    expect(c.messages.map((m) => m.fromUser), [true, false, false]);
  });

  test('a conversation without a title or messages', () async {
    h.backend.script('${P.conversations}/c3', [
      JsonReply(200, {
        'conversation': {
          'id': 'c3',
          'title': null,
          'createdAt': '2026-10-05T10:00:00.000Z',
          'updatedAt': '2026-10-05T10:00:00.000Z',
          'messages': <Object>[],
        },
      }),
    ]);
    expect(await repo.conversation('c3'), const Conversation(id: 'c3', title: null, messages: []));
  });

  test('each user message carries its answer\'s state; an unknown one reads as answered', () async {
    h.backend.script('${P.conversations}/c4', [
      JsonReply(
        200,
        conversationJson(
          'c4',
          const [('user', 'Bir'), ('assistant', 'Javob'), ('user', 'Ikki'), ('user', 'Uch'), ('user', 'To‘rt')],
          states: const {2: 'failed', 3: 'thinking', 4: 'answering'},
        ),
      ),
    ]);
    final c = await repo.conversation('c4');
    expect(c.messages.map((m) => m.replyState), [
      ReplyState.answered,
      null,
      ReplyState.failed,
      ReplyState.answered,
      ReplyState.answering,
    ]);
  });

  group('G2: the clothes an answer names', () {
    final tee = StylistItem(
      id: 'w-tee',
      category: 'shirt',
      subcategory: 'tshirt',
      colors: const ['white'],
      image: StylistItemImage(
        id: 'img-w-tee',
        url: 'https://media.test/w-tee.webp',
        thumbnailUrl: 'https://media.test/w-tee-t.webp',
        urlExpiresAt: DateTime.utc(2099),
      ),
    );
    const shoes = StylistItem(id: 'w-shoes', category: 'shoes', subcategory: null, colors: [], image: null);

    test(
      'an answer in a conversation: its id, its items in order (with or without a picture) and whether it can be saved',
      () async {
        h.backend.script('${P.conversations}/c1', [
          JsonReply(
            200,
            conversationJson(
              'c1',
              const [('user', 'Nima kiyay?'), ('assistant', 'Shu obraz.')],
              ids: const {1: 'a9'},
              shown: {
                1: (
                  [
                    stylistItemJson('w-tee'),
                    stylistItemJson('w-shoes', category: 'shoes', subcategory: null, colors: const [], image: false),
                  ],
                  answerOutfitJson(canSave: true),
                ),
              },
            ),
          ),
        ]);
        final answer = (await repo.conversation('c1')).messages[1];
        expect(answer.id, 'a9');
        expect(answer.items, [tee, shoes]);
        expect(answer.outfit, const AnswerOutfit(canSave: true));
        expect(answer.showsClothes, isTrue);
      },
    );

    test('a conversation: each message with its clothes', () async {
      h.backend.script('${P.conversations}/c1', [
        JsonReply(
          200,
          conversationJson(
            'c1',
            const [('user', 'Nima kiyay?'), ('assistant', 'Shu.')],
            shown: {
              1: ([stylistItemJson('w-tee')], answerOutfitJson(saved: 'o-2')),
            },
          ),
        ),
      ]);
      final c = await repo.conversation('c1');
      expect(c.messages[0].items, isEmpty);
      expect(c.messages[0].outfit, AnswerOutfit.none);
      expect(c.messages[1].items, [tee]);
      expect(c.messages[1].outfit, const AnswerOutfit(canSave: false, savedOutfitId: 'o-2'));
    });

    for (final status in [200, 201]) {
      test('saving an answer posts to its route and gives the outfit ($status)', () async {
        h.backend.script(P.answerOutfit('a9'), [JsonReply(status, savedOutfitJson('o-7'))]);
        expect(await repo.saveOutfit('a9'), 'o-7');
        final sent = h.backend.to(P.answerOutfit('a9')).single;
        expect(sent.method, 'POST');
        expect(sent.bodyText, isEmpty);
      });
    }
  });
}
