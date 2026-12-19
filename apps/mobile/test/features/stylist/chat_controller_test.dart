import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/core/app_policy/app_policy.dart';
import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/weather/data/cities.dart';
import 'package:atlas_mobile/core/weather/providers.dart';
import 'package:atlas_mobile/features/stylist/data/stylist_repository.dart';
import 'package:atlas_mobile/features/stylist/domain/conversation.dart';
import 'package:atlas_mobile/features/stylist/presentation/chat_controller.dart';
import 'package:atlas_mobile/features/stylist/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../outfits/outfit_fixtures.dart' show weatherJson, weatherUsedJson;
import 'stylist_fixtures.dart';

/// One conversation on a fake stylist server that stores what it accepts.
/// An accepted message is answered at once ([acceptAs] `answered`, the
/// answer [answer]) or waits ([acceptAs] `answering`) until [answerAll] or
/// [failAll]. [chatReplies] answer the next sends instead (null: accept).
/// With a [tester] the waits between reads run on its fake clock.
class Chat {
  Chat({this.key = newChatKey, this.tester}) {
    c = ProviderContainer(
      overrides: [
        ...appOverrides(h),
        weatherClockProvider.overrideWithValue(() => clock),
        featureSwitchesClockProvider.overrideWithValue(() => clock),
      ],
    );
    addTearDown(end);
    if (key != newChatKey) {
      server[key] = [messageJson('m0', 'user', 'Salom'), messageJson('m1', 'assistant', 'Assalomu alaykum!')];
    }
    h.backend.handlers[P.chat] = _accept;
    for (final id in const ['c1', 'c9']) {
      h.backend.handlers['${P.conversations}/$id'] = (_) => convReply ?? _transcript(id);
    }
    h.backend.script(P.weather, [JsonReply(200, weatherJson(fetchedAt: DateTime.utc(2026, 10, 5, 10)))]);
    h.backend.script(P.conversations, [
      JsonReply(200, conversationsJson(const ['c1'])),
    ]);
  }

  final String key;
  final WidgetTester? tester;
  final h = SessionHarness(stored: pair(1));
  late final ProviderContainer c;
  DateTime clock = DateTime.utc(2026, 10, 5, 10, 5);

  /// The server's conversations, by id.
  final server = <String, List<Map<String, Object?>>>{};
  var _ended = false;

  /// Replaces the server's answer to reading the conversation.
  FakeReply? convReply;
  final chatReplies = <FakeReply?>[];
  String acceptAs = 'answered';
  String answer = 'Ko‘k shim va oq ko‘ylak mos keladi.';
  List<Map<String, Object?>> answerItems = const [];
  Map<String, Object?>? answerOutfit;
  var _accepted = 0;

  ChatController get ctl => c.read(chatControllerProvider(key).notifier);
  ChatState get state => c.read(chatControllerProvider(key));
  List<Map<String, Object?>> get bodies =>
      h.backend.to(P.chat).map((r) => jsonDecode(r.bodyText) as Map<String, Object?>).toList();
  int reads([String id = 'c1']) => h.backend.calls('${P.conversations}/$id');

  FakeReply _accept(SentRequest r) {
    if (chatReplies.isNotEmpty) {
      if (chatReplies.removeAt(0) case final reply?) return reply;
    }
    final body = jsonDecode(r.bodyText) as Map<String, Object?>;
    final id = body['conversationId'] as String? ?? 'c1';
    final text = body['message']! as String;
    final n = ++_accepted;
    final messages = server.putIfAbsent(id, () => []);
    messages.add(messageJson('u$n', 'user', text, state: acceptAs));
    if (acceptAs == 'answered') {
      messages.add(messageJson('a$n', 'assistant', answer, items: answerItems, outfit: answerOutfit));
    }
    return JsonReply(202, sentJson(id, messageId: 'u$n', content: text, replyState: acceptAs));
  }

  FakeReply _transcript(String id) => switch (server[id]) {
    final messages? => JsonReply(
      200,
      conversationOf(id, [
        for (final m in messages) {...m},
      ]),
    ),
    null => JsonReply(404, errorBody('NOT_FOUND')),
  };

  /// The server prepared every waiting answer.
  void answerAll() {
    for (final messages in server.values) {
      for (final (i, m) in messages.indexed.toList().reversed) {
        if (m['replyState'] != 'answering') continue;
        m['replyState'] = 'answered';
        messages.insert(i + 1, messageJson('a-${m['id']}', 'assistant', answer));
      }
    }
  }

  /// The server gave up on every waiting answer.
  void failAll() {
    for (final messages in server.values) {
      for (final m in messages) {
        if (m['replyState'] == 'answering') m['replyState'] = 'failed';
      }
    }
  }

  /// "Qayta urinish" on [messageId]: the server accepts it ([reply] null)
  /// and prepares the answer again.
  void retries(String messageId, {FakeReply? reply}) {
    h.backend.handlers[P.retry(messageId)] = (_) {
      if (reply != null) return reply;
      for (final MapEntry(key: id, value: messages) in server.entries) {
        for (final m in messages) {
          if (m['id'] != messageId) continue;
          m['replyState'] = 'answering';
          return JsonReply(
            202,
            sentJson(id, messageId: messageId, content: m['content']! as String, replyState: 'answering'),
          );
        }
      }
      return JsonReply(404, errorBody('NOT_FOUND'));
    };
  }

  /// Lets the pending requests and their answers run (on a [tester] the
  /// clock does not move, but zero-length timers fire).
  Future<void> settle() async {
    if (tester case final t?) {
      for (var i = 0; i < 20; i++) {
        await t.pump(Duration.zero);
      }
    } else {
      await pumpEventQueue(times: 100);
    }
  }

  /// Waits for [f] and what it started (on a [tester] without moving the
  /// clock).
  Future<T> run<T>(Future<T> f) async {
    if (tester == null) {
      final value = await f;
      await settle();
      return value;
    }
    var finished = false;
    late T value;
    unawaited(
      f.then((v) {
        value = v;
        finished = true;
      }),
    );
    for (var i = 0; i < 50 && !finished; i++) {
      await tester!.pump(Duration.zero);
    }
    if (!finished) fail('did not finish without the clock moving');
    await settle();
    return value;
  }

  Future<SendResult> send(String draft, {String? occasion, bool confirmResend = false}) =>
      run(ctl.send(draft, occasion: occasion, confirmResend: confirmResend));

  /// Moves the [tester]'s clock by [d].
  Future<void> wait(Duration d) async {
    await tester!.pump(d);
    await settle();
  }

  /// Closes the app's side (and its pending waits) before a [tester]
  /// checks that no timer is left.
  void end() {
    if (_ended) return;
    _ended = true;
    c.dispose();
  }

  Future<void> start() async {
    if (tester == null) {
      await h.session.restore();
    } else {
      unawaited(h.session.restore());
    }
    await settle();
    c.listen(chatControllerProvider(key), (_, _) {});
    for (var i = 0; i < 20 && state.status == ChatStatus.loading; i++) {
      await settle();
    }
  }
}

void main() {
  group('message validation (1–2000, trimmed)', () {
    test('rules', () {
      expect(StylistLimits.validMessage('  salom  '), 'salom');
      expect(StylistLimits.validMessage('   '), isNull);
      expect(StylistLimits.validMessage('a' * 2000), hasLength(2000));
      expect(StylistLimits.validMessage('a' * 2001), isNull);
      expect(StylistLimits.validMessage('  ${'a' * 2000}  '), hasLength(2000), reason: 'trimmed before counting');
    });

    test('invalid text is never sent', () async {
      final ch = Chat();
      await ch.start();
      expect(await ch.send('   '), SendResult.invalid);
      expect(await ch.send('a' * 2001), SendResult.invalid);
      expect(ch.h.backend.calls(P.chat), 0);
    });
  });

  group('send', () {
    test('new chat: one POST with the trimmed message; the new id is kept and the answer read', () async {
      final ch = Chat();
      await ch.start();
      expect(await ch.send('  Bugun nima kiyay?  '), SendResult.sent);
      expect(ch.bodies, [
        {'message': 'Bugun nima kiyay?'},
      ]);
      expect(ch.state.conversationId, 'c1');
      expect(ch.state.messages.map((m) => (m.role, m.content)), [
        ('user', 'Bugun nima kiyay?'),
        ('assistant', 'Ko‘k shim va oq ko‘ylak mos keladi.'),
      ]);
      expect(ch.state.sent, 1);
      expect(ch.state.pending, isNull);
    });

    test('the next message continues the same conversation', () async {
      final ch = Chat();
      await ch.start();
      await ch.send('Birinchi');
      await ch.send('Ikkinchi');
      expect(ch.bodies.map((b) => b['conversationId']), [null, 'c1']);
      expect(ch.state.messages, hasLength(4));
    });

    test('an existing conversation is loaded first and its id sent', () async {
      final ch = Chat(key: 'c1');
      await ch.start();
      expect(ch.state.messages.map((m) => m.content), ['Salom', 'Assalomu alaykum!']);
      await ch.send('Davom etamiz');
      expect(ch.bodies.single['conversationId'], 'c1');
      expect(ch.state.messages, hasLength(4));
    });

    test('the server answers with ANOTHER id (unknown/foreign id): switch to it, old messages not mixed in', () async {
      final ch = Chat(key: 'c1');
      ch.chatReplies.add(JsonReply(202, sentJson('c9', messageId: 'x1', content: 'Salom', replyState: 'answered')));
      ch.server['c9'] = [
        messageJson('x1', 'user', 'Salom'),
        messageJson('x2', 'assistant', 'Ko‘k shim va oq ko‘ylak mos keladi.'),
      ];
      await ch.start();
      await ch.send('Salom');
      expect(ch.state.conversationId, 'c9');
      expect(ch.state.startedNewConversation, isTrue);
      expect(ch.state.messages.map((m) => m.content), ['Salom', 'Ko‘k shim va oq ko‘ylak mos keladi.']);
    });

    test('occasion is sent as event; weather only when FRESH', () async {
      final ch = Chat();
      await ch.start();
      await ch.c.read(weatherControllerProvider.notifier).chooseCity(Cities.all.first);
      await ch.send('Nima kiyay?', occasion: 'wedding');
      expect(ch.bodies.last, {'message': 'Nima kiyay?', 'event': 'wedding', 'weather': weatherUsedJson()});
      ch.clock = DateTime.utc(2026, 10, 5, 10, 30); // fetchedAt 10:00 + 30 min → stale
      await ch.send('Yana?');
      expect(ch.bodies.last.containsKey('weather'), isFalse, reason: 'stale weather is never sent');
    });

    test('double tap → one POST', () async {
      final ch = Chat();
      await ch.start();
      ch.h.backend.gates[P.chat] = Gate();
      final a = ch.ctl.send('Salom');
      final b = ch.ctl.send('Salom');
      await pumpEventQueue();
      ch.h.backend.gates[P.chat]!.open();
      expect(await Future.wait([a, b]), containsAll([SendResult.sent, SendResult.blocked]));
      expect(ch.h.backend.calls(P.chat), 1);
    });

    test('401 → refresh → the message is re-sent once with the new token', () async {
      final ch = Chat();
      await ch.start();
      ch.h.backend.script(P.refresh, [JsonReply(200, pairJson(2))]);
      ch.chatReplies.add(JsonReply(401, errorBody('UNAUTHORIZED')));
      expect(await ch.send('Salom'), SendResult.sent);
      expect(ch.h.bearers(P.chat), ['Bearer ${access(1)}', 'Bearer ${access(2)}']);
    });
  });

  group('failures', () {
    test('4xx → failed: nothing stored, no message added, nothing re-sent', () async {
      final ch = Chat();
      ch.chatReplies.add(JsonReply(400, errorBody('VALIDATION_ERROR')));
      await ch.start();
      expect(await ch.send('Salom'), SendResult.failed);
      expect(ch.state.send, SendStatus.failed);
      expect(ch.state.messages, isEmpty);
      expect(ch.state.sent, 0, reason: 'the composer keeps the draft');
      expect(ch.h.backend.calls(P.chat), 1);
      expect(ch.state.resendNeedsConfirmation, isFalse, reason: 'definitely not stored: sending again is safe');
    });

    for (final (name, reply) in [
      ('receive timeout', TransportFailure(DioExceptionType.receiveTimeout) as FakeReply),
      ('connection error', TransportFailure(DioExceptionType.connectionError)),
      ('5xx', JsonReply(500, errorBody('INTERNAL'))),
    ]) {
      test('$name → UNKNOWN: never re-sent automatically; the draft stays', () async {
        final ch = Chat();
        ch.chatReplies.add(reply);
        await ch.start();
        expect(await ch.send('Salom'), SendResult.unknown);
        expect(ch.state.send, SendStatus.unknown);
        expect(ch.state.sent, 0);
        expect(ch.h.backend.calls(P.chat), 1);
      });
    }

    test('after UNKNOWN, sending again needs explicit confirmation (may duplicate)', () async {
      final ch = Chat();
      ch.chatReplies.add(TransportFailure(DioExceptionType.receiveTimeout));
      await ch.start();
      await ch.send('Salom');
      expect(await ch.send('Salom'), SendResult.needsConfirmation);
      expect(ch.h.backend.calls(P.chat), 1);
      expect(await ch.send('Salom', confirmResend: true), SendResult.sent);
      expect(ch.h.backend.calls(P.chat), 2);
      expect(ch.state.resendNeedsConfirmation, isFalse);
    });

    test('a replayed message already shown keeps its place before its answer', () async {
      final ch = Chat(key: 'c1');
      ch.chatReplies.add(TransportFailure(DioExceptionType.receiveTimeout));
      await ch.start();
      expect(await ch.send('Yana'), SendResult.unknown);
      // The first attempt was stored and answered: the refresh shows both.
      ch.server['c1']!.addAll([
        messageJson('u1', 'user', 'Yana', createdAt: '2026-10-05T10:02:00.000Z'),
        messageJson('a1', 'assistant', 'Javob.', createdAt: '2026-10-05T10:03:00.000Z'),
      ]);
      await ch.run(ch.ctl.refresh());
      ch.chatReplies.add(JsonReply(202, sentJson('c1', messageId: 'u1', content: 'Yana', replyState: 'answered')));
      final gate = ch.h.backend.gates['${P.conversations}/c1'] = Gate();
      expect(await ch.send('Yana', confirmResend: true), SendResult.sent);
      expect(ch.state.messages.map((m) => m.id), ['m0', 'm1', 'u1', 'a1']);
      gate.open();
      await ch.settle();
      expect(ch.state.messages.map((m) => m.id), ['m0', 'm1', 'u1', 'a1']);
    });

    test(
      'refresh after UNKNOWN shows the SERVER transcript as is (no matching, no POST); confirmation still required',
      () async {
        final ch = Chat(key: 'c1');
        ch.chatReplies.add(TransportFailure(DioExceptionType.receiveTimeout));
        await ch.start();
        await ch.send('Kecha nima kiydim?');
        ch.convReply = JsonReply(
          200,
          conversationJson('c1', const [
            ('user', 'Salom'),
            ('assistant', 'Assalomu alaykum!'),
            ('user', 'Kecha nima kiydim?'),
            ('assistant', 'Server javobi'),
          ]),
        );
        await ch.ctl.refresh();
        expect(ch.state.messages.map((m) => (m.role, m.content)), [
          ('user', 'Salom'),
          ('assistant', 'Assalomu alaykum!'),
          ('user', 'Kecha nima kiydim?'),
          ('assistant', 'Server javobi'),
        ], reason: 'the server transcript replaces the local one exactly (no merging, no matching)');
        expect(ch.state.send, SendStatus.idle);
        expect(ch.state.pending, isNull);
        expect(ch.state.resendNeedsConfirmation, isTrue);
        expect(ch.h.backend.calls(P.chat), 1);
      },
    );

    test('a terminal session error → failed, nothing re-sent', () async {
      final ch = Chat();
      ch.h.backend.script(P.refresh, [JsonReply(401, errorBody('SESSION_REVOKED'))]);
      ch.chatReplies.add(JsonReply(401, errorBody('UNAUTHORIZED')));
      await ch.start();
      expect(await ch.send('Salom'), SendResult.failed);
      expect(ch.h.backend.calls(P.chat), 1);
    });
  });

  group('Phase 4.2: idempotency and AI errors', () {
    String? keyOf(Chat ch, int i) => ch.h.backend.to(P.chat)[i].header('Idempotency-Key') as String?;

    test('every explicit send carries its own Idempotency-Key', () async {
      final ch = Chat();
      await ch.start();
      await ch.send('Birinchi');
      await ch.send('Ikkinchi');
      final a = keyOf(ch, 0), b = keyOf(ch, 1);
      expect(a, matches(RegExp(r'^[A-Za-z0-9_-]{8,128}$')));
      expect(b, isNot(a));
    });

    test('after UNKNOWN, a confirmed re-send of the same text repeats the exact request (same key and body)', () async {
      final ch = Chat();
      ch.chatReplies.add(TransportFailure(DioExceptionType.receiveTimeout));
      await ch.start();
      await ch.c.read(weatherControllerProvider.notifier).chooseCity(Cities.all.first);
      expect(await ch.send('Salom', occasion: 'work'), SendResult.unknown);
      ch.clock = DateTime.utc(
        2026,
        10,
        5,
        10,
        40,
      ); // weather is stale by now: the repeat still carries the original snapshot
      expect(await ch.send('Salom', occasion: 'work', confirmResend: true), SendResult.sent);
      expect(keyOf(ch, 1), keyOf(ch, 0));
      expect(ch.bodies[1], ch.bodies[0]);
      expect(ch.state.messages.where((m) => m.fromUser), hasLength(1));
    });

    test('after UNKNOWN, a confirmed send of DIFFERENT text is a new request with a new key', () async {
      final ch = Chat();
      ch.chatReplies.add(TransportFailure(DioExceptionType.receiveTimeout));
      await ch.start();
      await ch.send('Salom');
      expect(await ch.send('Boshqa savol', confirmResend: true), SendResult.sent);
      expect(keyOf(ch, 1), isNot(keyOf(ch, 0)));
    });

    test(
      '503 AI_UNAVAILABLE → failed (the server stored nothing): draft kept, no confirmation needed, new key next time',
      () async {
        final ch = Chat();
        ch.chatReplies.add(JsonReply(503, errorBody('AI_UNAVAILABLE'), headers: {'Retry-After': '15'}));
        await ch.start();
        expect(await ch.send('Salom'), SendResult.failed);
        expect(ch.state.send, SendStatus.failed);
        expect(ch.state.failure!.userMessage, contains('AI xizmati hozir ishlamayapti'));
        expect(ch.state.resendNeedsConfirmation, isFalse);
        expect(ch.state.messages, isEmpty);
        expect(ch.h.backend.calls(P.chat), 1, reason: 'never retried automatically');
        expect(await ch.send('Salom'), SendResult.sent);
        expect(keyOf(ch, 1), isNot(keyOf(ch, 0)));
      },
    );

    test('429 AI_QUOTA_EXCEEDED → failed with the daily-limit message', () async {
      final ch = Chat();
      ch.chatReplies.add(JsonReply(429, errorBody('AI_QUOTA_EXCEEDED'), headers: {'Retry-After': '3600'}));
      await ch.start();
      expect(await ch.send('Salom'), SendResult.failed);
      expect(ch.state.failure!.userMessage, contains('limiti tugadi'));
      expect(ch.state.resendNeedsConfirmation, isFalse);
    });

    test('429 RATE_LIMITED (three answers already prepared) → failed: draft kept, nothing read', () async {
      final ch = Chat(key: 'c1');
      await ch.start();
      final reads = ch.reads();
      ch.chatReplies.add(JsonReply(429, errorBody('RATE_LIMITED'), headers: {'Retry-After': '10'}));
      expect(await ch.send('Salom'), SendResult.failed);
      expect(ch.state.send, SendStatus.failed);
      expect(ch.state.sent, 0, reason: 'the composer keeps the draft');
      expect(ch.state.resendNeedsConfirmation, isFalse);
      expect(ch.state.messages.map((m) => m.content), ['Salom', 'Assalomu alaykum!']);
      expect(ch.reads(), reads);
    });

    test('404 for the conversation → failed; the app does not switch conversations', () async {
      final ch = Chat(key: 'c1');
      ch.chatReplies.add(JsonReply(404, errorBody('NOT_FOUND')));
      await ch.start();
      expect(await ch.send('Salom'), SendResult.failed);
      expect(ch.state.conversationId, 'c1');
      expect(ch.state.startedNewConversation, isFalse);
      expect(ch.state.messages.map((m) => m.content), ['Salom', 'Assalomu alaykum!']);
    });

    test(
      '409 IDEMPOTENCY_IN_PROGRESS is not a definite failure → unknown (the first attempt may still be stored)',
      () async {
        final ch = Chat();
        ch.chatReplies.add(JsonReply(409, errorBody('IDEMPOTENCY_IN_PROGRESS'), headers: {'Retry-After': '5'}));
        await ch.start();
        expect(await ch.send('Salom'), SendResult.unknown);
        expect(ch.state.resendNeedsConfirmation, isTrue);
      },
    );
  });

  group('P1.4: the stylist switched off', () {
    test(
      '503 FEATURE_DISABLED → the switch goes off; no error, no unknown; the draft is the user\'s; nothing re-sent',
      () async {
        final ch = Chat(key: 'c1');
        ch.chatReplies.add(JsonReply(503, errorBody('FEATURE_DISABLED')));
        await ch.start();
        expect(await ch.send('Salom'), SendResult.failed);
        expect(ch.c.read(featureSwitchesProvider), const AppFeatures(stylist: false));
        expect(ch.state.send, SendStatus.idle);
        expect(ch.state.failure, isNull);
        expect(ch.state.pending, isNull);
        expect(ch.state.resendNeedsConfirmation, isFalse);
        expect(ch.state.sent, 0, reason: 'the composer keeps the draft');
        expect(ch.state.messages.map((m) => m.content), ['Salom', 'Assalomu alaykum!']);
        expect(ch.h.backend.calls(P.chat), 1);
      },
    );

    test('while off, nothing is sent', () async {
      final ch = Chat();
      await ch.start();
      ch.c.read(featureSwitchesProvider.notifier).switchedOff(AppFeature.stylist);
      expect(await ch.send('Salom'), SendResult.blocked);
      expect(ch.h.backend.calls(P.chat), 0);
    });

    test('the refusal switches the stylist off even when the chat was closed meanwhile', () async {
      final ch = Chat();
      final gate = ch.h.backend.gates[P.chat] = Gate();
      ch.chatReplies.add(JsonReply(503, errorBody('FEATURE_DISABLED')));
      final sub = ch.c.listen(chatControllerProvider(newChatKey), (_, _) {});
      await ch.h.session.restore();
      final sending = ch.ctl.send('Salom');
      await pumpEventQueue();
      sub.close();
      await pumpEventQueue();
      gate.open();
      expect(await sending, SendResult.failed);
      expect(ch.c.read(featureSwitchesProvider).stylist, isFalse);
    });

    test('a refused confirmed re-send of a lost message keeps its outcome unknown and its key', () async {
      final ch = Chat();
      ch.chatReplies.addAll([
        TransportFailure(DioExceptionType.receiveTimeout),
        JsonReply(503, errorBody('FEATURE_DISABLED')),
      ]);
      await ch.start();
      expect(await ch.send('Salom'), SendResult.unknown);
      expect(await ch.send('Salom', confirmResend: true), SendResult.failed);
      expect(ch.c.read(featureSwitchesProvider).stylist, isFalse);
      expect(ch.state.send, SendStatus.unknown, reason: 'the first attempt may still have been stored');
      expect(ch.state.resendNeedsConfirmation, isTrue);

      // Back on: an answer at least 30 s after the refusal.
      ch.clock = ch.clock.add(const Duration(seconds: 30));
      ch.c.read(featureSwitchesProvider.notifier).apply(AppFeatures.defaults);
      expect(await ch.send('Salom'), SendResult.needsConfirmation);
      expect(await ch.send('Salom', confirmResend: true), SendResult.sent);
      final keys = [for (final r in ch.h.backend.to(P.chat)) r.header('Idempotency-Key')];
      expect(keys, hasLength(3));
      expect(keys[2], keys[0], reason: 'the server can still return the stored answer');
      expect(ch.state.messages.where((m) => m.fromUser), hasLength(1));
    });
  });

  group('loading', () {
    test('a missing conversation → notFound', () async {
      final ch = Chat(key: 'c1')..convReply = JsonReply(404, errorBody('NOT_FOUND'));
      await ch.start();
      expect(ch.state.status, ChatStatus.notFound);
      expect(await ch.send('Salom'), SendResult.blocked);
    });

    test('offline load → loadFailed → retry', () async {
      final ch = Chat(key: 'c1')..convReply = TransportFailure(DioExceptionType.connectionError);
      await ch.start();
      expect(ch.state.status, ChatStatus.loadFailed);
      ch.convReply = JsonReply(200, conversationJson('c1', const [('user', 'a')]));
      await ch.ctl.retryLoad();
      expect(ch.state.status, ChatStatus.ready);
    });
  });

  group('G2: the clothes of an answer', () {
    test('the answer read after a send keeps its id, its clothes and whether it can be saved', () async {
      final ch = Chat()
        ..answerItems = outfitItemsJson()
        ..answerOutfit = answerOutfitJson(canSave: true);
      await ch.start();
      await ch.send('Nima kiyay?');
      final answer = ch.state.messages.last;
      expect(answer.id, 'a1');
      expect(answer.items.map((i) => i.id), ['w-tee', 'w-jeans', 'w-shoes']);
      expect(answer.outfit, const AnswerOutfit(canSave: true));
      expect(ch.state.messages.first.items, isEmpty);
    });

    Future<Chat> withSavable() async {
      final ch = Chat(key: 'c1');
      ch.server['c1'] = [
        messageJson('m0', 'user', 'Nima kiyay?'),
        messageJson('m1', 'assistant', 'Shu obraz.', items: outfitItemsJson(), outfit: answerOutfitJson(canSave: true)),
      ];
      await ch.start();
      return ch;
    }

    test('saving: one POST, then the answer names its outfit', () async {
      final ch = await withSavable();
      final done = Completer<FakeReply>();
      ch.h.backend.handlers[P.answerOutfit('m1')] = (_) => done.future;
      final saving = ch.ctl.saveOutfit('m1');
      await pumpEventQueue();
      expect(ch.state.answerSave?.messageId, 'm1');
      expect(ch.state.answerSave?.running, isTrue);
      // A second tap while it runs sends nothing.
      expect(await ch.ctl.saveOutfit('m1'), isNull);
      done.complete(JsonReply(201, savedOutfitJson('o-1')));
      expect(await saving, 'o-1');
      expect(ch.h.backend.calls(P.answerOutfit('m1')), 1);
      expect(ch.state.answerSave, isNull);
      expect(ch.state.messages[1].outfit, const AnswerOutfit(canSave: false, savedOutfitId: 'o-1'));
      expect(ch.state.messages[1].items, hasLength(3), reason: 'the clothes stay');
    });

    test('an answer that cannot be saved, or no such answer: nothing is sent', () async {
      final ch = Chat(key: 'c1');
      await ch.start();
      expect(await ch.ctl.saveOutfit('m1'), isNull);
      expect(await ch.ctl.saveOutfit('nope'), isNull);
      expect(ch.h.backend.calls(P.answerOutfit('m1')), 0);
    });

    test('offline: the reason is kept and the button stays; a retry saves', () async {
      final ch = await withSavable();
      ch.h.backend.script(P.answerOutfit('m1'), [
        TransportFailure(DioExceptionType.connectionError),
        JsonReply(200, savedOutfitJson('o-1')),
      ]);
      expect(await ch.ctl.saveOutfit('m1'), isNull);
      expect(ch.state.answerSave?.failure, isNotNull);
      expect(ch.state.answerSave?.running, isFalse);
      expect(ch.state.messages[1].outfit.canSave, isTrue);
      expect(await ch.ctl.saveOutfit('m1'), 'o-1');
      expect(ch.state.answerSave, isNull);
      expect(ch.state.messages[1].outfit.savedOutfitId, 'o-1');
    });

    for (final code in ['VALIDATION_ERROR', 'NOT_FOUND']) {
      test('$code: the clothes are no outfit any more — the button goes, the reason stays', () async {
        final ch = await withSavable();
        ch.h.backend.script(P.answerOutfit('m1'), [JsonReply(code == 'NOT_FOUND' ? 404 : 400, errorBody(code))]);
        expect(await ch.ctl.saveOutfit('m1'), isNull);
        expect(ch.state.messages[1].outfit, AnswerOutfit.none);
        expect(ch.state.answerSave?.failure, isNotNull);
      });
    }

    test('a failed save\'s reason goes once the conversation is reloaded', () async {
      final ch = await withSavable();
      ch.h.backend.script(P.answerOutfit('m1'), [TransportFailure(DioExceptionType.connectionError)]);
      await ch.ctl.saveOutfit('m1');
      expect(ch.state.answerSave?.failure, isNotNull);
      await ch.ctl.refresh();
      expect(ch.state.answerSave, isNull);
    });

    test('a failed save\'s reason goes once a message is sent', () async {
      final ch = await withSavable();
      ch.h.backend.script(P.answerOutfit('m1'), [TransportFailure(DioExceptionType.connectionError)]);
      await ch.ctl.saveOutfit('m1');
      expect(await ch.send('Rahmat'), SendResult.sent);
      expect(ch.state.answerSave, isNull);
    });

    test('a running save is kept by a reload and finishes on the reloaded answer', () async {
      final ch = await withSavable();
      final done = Completer<FakeReply>();
      ch.h.backend.handlers[P.answerOutfit('m1')] = (_) => done.future;
      final saving = ch.ctl.saveOutfit('m1');
      await pumpEventQueue();
      await ch.ctl.refresh();
      expect(ch.state.answerSave?.running, isTrue);
      done.complete(JsonReply(201, savedOutfitJson('o-1')));
      expect(await saving, 'o-1');
      expect(ch.state.messages[1].outfit.savedOutfitId, 'o-1');
    });

    test('which answers show their clothes, and when the quick replies are offered', () async {
      final ch = await withSavable();
      expect(ch.state.messages.map((m) => m.showsClothes), [false, true]);
      expect(ch.state.quickRepliesOffered, isTrue);
      await ch.send('Rahmat');
      // The newest answer names no clothes.
      expect(ch.state.messages.last.showsClothes, isFalse);
      expect(ch.state.quickRepliesOffered, isFalse);
    });
  });

  group('B12-2: the answer is prepared after the message is stored', () {
    Future<Chat> waiting(WidgetTester tester, {String key = newChatKey}) async {
      final ch = Chat(key: key, tester: tester)..acceptAs = 'answering';
      await ch.start();
      return ch;
    }

    testWidgets('the message shows at once as answering; nothing more is sent until the answer is there', (
      tester,
    ) async {
      final ch = await waiting(tester);
      expect(await ch.send('Bugun nima kiyay?'), SendResult.sent);
      expect(ch.state.sent, 1, reason: 'the draft clears at once');
      expect(ch.state.messages.map((m) => (m.role, m.content, m.replyState)), [
        ('user', 'Bugun nima kiyay?', ReplyState.answering),
      ]);
      expect(ch.state.answering, isTrue);
      expect(ch.state.canSend, isFalse);
      expect(await ch.send('Yana bir savol'), SendResult.blocked);
      expect(ch.h.backend.calls(P.chat), 1);
      expect(ch.state.quickRepliesOffered, isFalse);
      ch.end();
    });

    testWidgets('reads after 1, 2, 4, 5, 5 s until the answer is there; then no more reads', (tester) async {
      final ch = await waiting(tester);
      ch.c.listen(conversationListProvider, (_, _) {});
      await ch.settle();
      await ch.send('Bugun nima kiyay?');
      final lists = ch.h.backend.calls(P.conversations);
      for (final (n, s) in [(1, 1), (2, 2), (3, 4), (4, 5), (5, 5)]) {
        await ch.wait(Duration(seconds: s) - const Duration(milliseconds: 1));
        expect(ch.reads(), n - 1, reason: 'not before $s s');
        await ch.wait(const Duration(milliseconds: 1));
        expect(ch.reads(), n);
        expect(ch.state.answering, isTrue);
      }
      ch.answerAll();
      await ch.wait(ChatController.lastWait);
      expect(ch.reads(), 6);
      expect(ch.state.messages.map((m) => (m.role, m.replyState)), [
        ('user', ReplyState.answered),
        ('assistant', null),
      ]);
      expect(ch.state.canSend, isTrue);
      expect(ch.h.backend.calls(P.conversations), greaterThan(lists), reason: 'the list shows the new answer');
      await ch.wait(const Duration(seconds: 30));
      expect(ch.reads(), 6);
      expect(await ch.send('Rahmat'), SendResult.sent, reason: 'the next message goes');
      ch.end();
    });

    testWidgets('a failed answer: Qayta urinish on the last message, no more reads; it asks again', (tester) async {
      final ch = await waiting(tester);
      await ch.send('Bugun nima kiyay?');
      ch.failAll();
      await ch.wait(ChatController.firstWait);
      expect(ch.state.messages.single.replyState, ReplyState.failed);
      expect(ch.state.retriableId, 'u1');
      expect(ch.state.answering, isFalse);
      expect(ch.state.canSend, isTrue, reason: 'a new message may be sent instead');
      await ch.wait(const Duration(seconds: 30));
      expect(ch.reads(), 1);

      ch.retries('u1');
      await ch.run(ch.ctl.retry('u1'));
      expect(ch.h.backend.calls(P.retry('u1')), 1);
      expect(ch.state.messages.single.replyState, ReplyState.answering);
      expect(ch.state.retriableId, isNull);
      expect(ch.state.retrying, isFalse);
      ch.answerAll();
      await ch.wait(ChatController.firstWait);
      expect(ch.reads(), 2);
      expect(ch.state.messages.map((m) => m.role), ['user', 'assistant']);
      ch.end();
    });

    testWidgets('Qayta urinish only for the last message, once at a time', (tester) async {
      final ch = Chat(key: 'c1', tester: tester);
      ch.server['c1'] = [
        messageJson('u1', 'user', 'Birinchi', state: 'failed'),
        messageJson('u2', 'user', 'Ikkinchi', state: 'failed'),
      ];
      await ch.start();
      expect(ch.state.retriableId, 'u2');
      ch
        ..retries('u1')
        ..retries('u2');
      await ch.run(ch.ctl.retry('u1'));
      expect(ch.h.backend.calls(P.retry('u1')), 0, reason: 'a message followed by another was given up');
      final gate = ch.h.backend.gates[P.retry('u2')] = Gate();
      final first = ch.ctl.retry('u2');
      await ch.settle();
      expect(ch.state.retrying, isTrue);
      await ch.run(ch.ctl.retry('u2'));
      gate.open();
      await ch.run(first);
      expect(ch.h.backend.calls(P.retry('u2')), 1);
      ch.end();
    });

    for (final (name, reply, readsAgain) in [
      ('CONFLICT (already asked again elsewhere)', JsonReply(409, errorBody('CONFLICT')) as FakeReply, true),
      ('RATE_LIMITED', JsonReply(429, errorBody('RATE_LIMITED')), false),
      ('AI_QUOTA_EXCEEDED', JsonReply(429, errorBody('AI_QUOTA_EXCEEDED')), false),
      ('a lost answer', TransportFailure(DioExceptionType.connectionError), true),
    ]) {
      testWidgets('Qayta urinish refused: $name → its reason shown${readsAgain ? '; the conversation read' : ''}', (
        tester,
      ) async {
        final ch = Chat(key: 'c1', tester: tester);
        ch.server['c1'] = [messageJson('u1', 'user', 'Salom', state: 'failed')];
        await ch.start();
        ch.retries('u1', reply: reply);
        await ch.run(ch.ctl.retry('u1'));
        expect(ch.state.retryFailure, isNotNull);
        expect(ch.state.retrying, isFalse);
        expect(ch.reads(), readsAgain ? 2 : 1);
        expect(ch.state.retriableId, 'u1', reason: 'still offered');
        ch.end();
      });
    }

    testWidgets('Qayta urinish refused as switched off: the switch goes off, no error shown', (tester) async {
      final ch = Chat(key: 'c1', tester: tester);
      ch.server['c1'] = [messageJson('u1', 'user', 'Salom', state: 'failed')];
      await ch.start();
      ch.retries('u1', reply: JsonReply(503, errorBody('FEATURE_DISABLED')));
      await ch.run(ch.ctl.retry('u1'));
      expect(ch.c.read(featureSwitchesProvider).stylist, isFalse);
      expect(ch.state.retryFailure, isNull);
      await ch.run(ch.ctl.retry('u1'));
      expect(ch.h.backend.calls(P.retry('u1')), 1, reason: 'nothing is asked while switched off');
      ch.end();
    });

    testWidgets('send refused with CONFLICT (an answer prepared from another device): read, then wait for it', (
      tester,
    ) async {
      final ch = Chat(key: 'c1', tester: tester);
      await ch.start();
      ch.server['c1']!.add(messageJson('u7', 'user', 'Boshqa qurilmadan', state: 'answering'));
      ch.chatReplies.add(JsonReply(409, errorBody('CONFLICT')));
      expect(await ch.send('Salom'), SendResult.failed);
      expect(ch.state.send, SendStatus.failed);
      expect(ch.state.resendNeedsConfirmation, isFalse);
      expect(ch.state.sent, 0, reason: 'the draft stays');
      expect(ch.reads(), 2, reason: 'the load, then the read at once');
      expect(ch.state.answering, isTrue);
      ch.answerAll();
      await ch.wait(ChatController.firstWait);
      expect(ch.state.canSend, isTrue);
      expect(ch.state.messages.last.role, 'assistant');
      ch.end();
    });

    testWidgets('reopening a conversation whose answer is prepared resumes the reads', (tester) async {
      final ch = Chat(key: 'c1', tester: tester);
      ch.server['c1']!.add(messageJson('u3', 'user', 'Yana?', state: 'answering'));
      await ch.start();
      expect(ch.state.answering, isTrue);
      expect(ch.state.canSend, isFalse);
      ch.answerAll();
      await ch.wait(ChatController.firstWait);
      expect(ch.reads(), 2);
      expect(ch.state.answering, isFalse);
      expect(ch.state.messages.last.content, 'Ko‘k shim va oq ko‘ylak mos keladi.');
      ch.end();
    });

    testWidgets('closing the chat stops the reads', (tester) async {
      final ch = Chat(tester: tester)..acceptAs = 'answering';
      unawaited(ch.h.session.restore());
      await ch.settle();
      final sub = ch.c.listen(chatControllerProvider(newChatKey), (_, _) {});
      await ch.send('Salom');
      expect(ch.state.answering, isTrue);
      sub.close();
      await ch.settle();
      await ch.wait(const Duration(seconds: 30));
      expect(ch.reads(), 0);
      ch.end();
    });

    testWidgets('the conversation deleted meanwhile (404): not found, no more reads', (tester) async {
      final ch = await waiting(tester);
      await ch.send('Salom');
      ch.server.remove('c1');
      await ch.wait(ChatController.firstWait);
      expect(ch.state.status, ChatStatus.notFound);
      await ch.wait(const Duration(seconds: 30));
      expect(ch.reads(), 1);
      ch.end();
    });

    testWidgets('a read that fails otherwise keeps waiting', (tester) async {
      final ch = await waiting(tester);
      await ch.send('Salom');
      ch.convReply = TransportFailure(DioExceptionType.connectionError);
      await ch.wait(ChatController.firstWait);
      expect(ch.state.answering, isTrue);
      expect(ch.state.status, ChatStatus.ready);
      ch
        ..convReply = null
        ..answerAll();
      await ch.wait(const Duration(seconds: 2));
      expect(ch.state.answering, isFalse);
      ch.end();
    });

    for (final (name, reply) in [
      ('refused for good (403)', JsonReply(403, errorBody('FORBIDDEN'))),
      ('a fault of this app (an answer it cannot read)', JsonReply(200, {'conversation': 'not a conversation'})),
    ]) {
      testWidgets('a read $name stops the reads; refreshing shows the conversation and resumes them', (tester) async {
        final ch = await waiting(tester);
        await ch.send('Salom');
        ch.convReply = reply;
        await ch.wait(ChatController.firstWait);
        expect(ch.state.followFailure, isNotNull);
        expect(ch.state.status, ChatStatus.ready);
        await ch.wait(const Duration(seconds: 30));
        expect(ch.reads(), 1, reason: 'not read again by itself');
        ch.convReply = null;
        await ch.run(ch.ctl.refresh());
        expect(ch.state.followFailure, isNull);
        ch.answerAll();
        await ch.wait(ChatController.firstWait);
        expect(ch.state.answering, isFalse, reason: 'the reads went on after the refresh');
        expect(ch.reads(), 3);
        ch.end();
      });
    }

    testWidgets('no reads while the app is not in front; back in front, one at once', (tester) async {
      final ch = await waiting(tester);
      await ch.send('Salom');
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await ch.wait(const Duration(minutes: 2));
      expect(ch.reads(), 0);
      ch.answerAll();
      for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await ch.settle();
      expect(ch.reads(), 1);
      expect(ch.state.answering, isFalse);
      ch.end();
    });

    testWidgets('an answer awaited while the app is already not in front is read only once back in front', (
      tester,
    ) async {
      final ch = await waiting(tester);
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      addTearDown(() => tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
      await ch.send('Salom');
      expect(ch.state.answering, isTrue);
      await ch.wait(const Duration(minutes: 2));
      expect(ch.reads(), 0);
      ch.answerAll();
      for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await ch.settle();
      expect(ch.reads(), 1);
      expect(ch.state.answering, isFalse);
      ch.end();
    });

    testWidgets('a read that started before a change here is not shown over it', (tester) async {
      final ch = Chat(key: 'c1', tester: tester);
      ch.server['c1'] = [
        messageJson('m0', 'user', 'Nima kiyay?'),
        messageJson(
          'm1',
          'assistant',
          'Shu obraz.',
          items: outfitItemsJson(),
          outfit: answerOutfitJson(canSave: true),
          createdAt: '2026-10-05T10:01:00.000Z',
        ),
        messageJson('u2', 'user', 'Yana?', state: 'answering', createdAt: '2026-10-05T10:02:00.000Z'),
      ];
      await ch.start();
      // The next read is held; meanwhile the answer's outfit is saved here,
      // and the held read still says it can be saved.
      final gate = ch.h.backend.gates['${P.conversations}/c1'] = Gate();
      await ch.wait(ChatController.firstWait);
      expect(ch.reads(), 2);
      ch.h.backend.script(P.answerOutfit('m1'), [JsonReply(201, savedOutfitJson('o-1'))]);
      expect(await ch.run(ch.ctl.saveOutfit('m1')), 'o-1');
      gate.open();
      await ch.settle();
      expect(ch.state.messages[1].outfit, const AnswerOutfit(canSave: false, savedOutfitId: 'o-1'));
      expect(ch.state.answering, isTrue, reason: 'the reads go on');
      ch.end();
    });

    testWidgets('a refused retry\'s reason goes once its message is no longer the one to retry', (tester) async {
      final ch = Chat(key: 'c1', tester: tester);
      ch.server['c1'] = [messageJson('u1', 'user', 'Salom', state: 'failed')];
      await ch.start();
      // Asked again from another device meanwhile: refused here, prepared there.
      ch.retries('u1', reply: JsonReply(409, errorBody('CONFLICT')));
      ch.server['c1']![0]['replyState'] = 'answering';
      await ch.run(ch.ctl.retry('u1'));
      expect(ch.state.retriableId, isNull);
      expect(ch.state.retryFailure, isNull);
      expect(ch.state.answering, isTrue);
      ch.answerAll();
      await ch.wait(ChatController.firstWait);
      expect(ch.state.messages.map((m) => m.role), ['user', 'assistant']);
      ch.end();
    });

    testWidgets('a replayed send whose answer is there already: read at once, no wait', (tester) async {
      final ch = Chat(tester: tester);
      await ch.start();
      expect(await ch.send('Salom'), SendResult.sent);
      expect(ch.reads(), 1);
      expect(ch.state.messages.map((m) => m.role), ['user', 'assistant']);
      ch.end();
    });
  });
}
