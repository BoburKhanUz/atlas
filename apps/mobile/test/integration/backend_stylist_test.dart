// Real-backend integration for the AI stylist (Phase 3.8, Phase 4.2,
// B12-2: the message is stored at once and the worker answers it): new and
// continued conversations, transcript order, list order, isolation
// (404), an unknown conversation id (404), an expired access token, an
// over-long message, and a lost answer resolved by reading the server or by
// a confirmed re-send with the same Idempotency-Key. Skipped unless
// ATLAS_IT_BASE_URL is set (local, disposable backend with its worker — see
// backend_session_test.dart). The local backend uses the mock AI provider,
// so every answer is the deterministic "Demo rejim" text.
import 'dart:io';

import 'package:atlas_mobile/core/config/environment_config.dart';
import 'package:atlas_mobile/core/network/api_error_code.dart';
import 'package:atlas_mobile/core/network/idempotency_key.dart';
import 'package:atlas_mobile/core/network/providers.dart';
import 'package:atlas_mobile/core/session/providers.dart';
import 'package:atlas_mobile/core/session/session_tokens.dart';
import 'package:atlas_mobile/core/weather/providers.dart';
import 'package:atlas_mobile/features/stylist/data/stylist_repository.dart';
import 'package:atlas_mobile/features/stylist/domain/conversation.dart';
import 'package:atlas_mobile/features/stylist/presentation/chat_controller.dart';
import 'package:atlas_mobile/features/stylist/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_http.dart' show FakeNetwork;
import '../support/fake_location.dart';
import '../support/fake_session.dart' show MemorySecureStore;
import 'backend_session_test.dart' show backendSkip, Device, registered;
import 'backend_wardrobe_test.dart' show attempt, failureWith;

final _base = Platform.environment['ATLAS_IT_BASE_URL'];
const _chatPath = '/api/v1/stylist/chat';

/// The conversation [id] once no answer in it is being prepared (the
/// worker answers in about a second with the mock provider).
Future<Conversation> answered(StylistRepository repo, String id) async {
  final until = DateTime.now().add(const Duration(seconds: 30));
  while (true) {
    final c = await repo.conversation(id);
    if (!c.messages.any((m) => m.answering)) return c;
    if (DateTime.now().isAfter(until)) fail('no answer within 30 s');
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }
}

/// Waits until the chat shows no answer being prepared.
Future<void> chatAnswered(ProviderContainer c) async {
  final until = DateTime.now().add(const Duration(seconds: 30));
  while (c.read(chatControllerProvider(newChatKey)).answering) {
    if (DateTime.now().isAfter(until)) fail('no answer within 30 s');
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }
}

ProviderContainer appRun(Device d) {
  final c = ProviderContainer(
    overrides: [
      environmentConfigProvider.overrideWithValue(
        AtlasEnvironmentConfig.fromValues(environment: 'development', apiBaseUrl: _base!),
      ),
      deviceNetworkProvider.overrideWithValue(FakeNetwork()),
      sessionControllerProvider.overrideWithValue(d.session),
      secureKeyValueStoreProvider.overrideWithValue(d.kv),
      dioProvider.overrideWithValue(d.client.dio),
      atlasApiClientProvider.overrideWithValue(d.client),
      deviceLocatorProvider.overrideWithValue(FakeLocator()),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  // The chat stops polling with the app in the background (WidgetsBinding);
  // the test binding's fake HTTP client is not wanted here.
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  group('real backend: stylist', skip: backendSkip, () {
    test('new conversation → the message is stored at once; the worker stores the (mock) answer after it', () async {
      final d = await registered();
      final repo = StylistRepository(d.client);
      final r = await repo.send(idempotencyKey: newIdempotencyKey(), message: 'Bugun nima kiyay?');
      expect(r.conversationId, isNotEmpty);
      expect(r.message.content, 'Bugun nima kiyay?');
      expect(r.message.replyState, isNot(ReplyState.failed));
      final c = await answered(repo, r.conversationId);
      expect(c.messages.map((m) => (m.role, m.replyState)), [('user', ReplyState.answered), ('assistant', null)]);
      expect(c.messages.first.id, r.message.id);
      expect(c.messages.last.content, startsWith('Demo rejim:'), reason: 'local backend: mock provider');
      expect(c.title, 'Bugun nima kiyay?');
    });

    test('continuing: the same id; transcript roles and order are user, assistant, user, assistant', () async {
      final d = await registered();
      final repo = StylistRepository(d.client);
      final first = await repo.send(idempotencyKey: newIdempotencyKey(), message: 'Birinchi', occasion: 'work');
      await answered(repo, first.conversationId);
      final second = await repo.send(
        idempotencyKey: newIdempotencyKey(),
        message: 'Ikkinchi',
        conversationId: first.conversationId,
      );
      expect(second.conversationId, first.conversationId);
      final c = await answered(repo, first.conversationId);
      expect(c.messages.map((m) => m.role), ['user', 'assistant', 'user', 'assistant']);
      expect(c.messages.where((m) => m.fromUser).map((m) => m.content), ['Birinchi', 'Ikkinchi']);
      final times = c.messages.map((m) => m.createdAt!).toList();
      expect([...times]..sort(), times, reason: 'chronological');
    });

    test('the list is ordered by last activity (newest first)', () async {
      final d = await registered();
      final repo = StylistRepository(d.client);
      final a = (await repo.send(idempotencyKey: newIdempotencyKey(), message: 'A suhbat')).conversationId;
      await answered(repo, a);
      final b = (await repo.send(idempotencyKey: newIdempotencyKey(), message: 'B suhbat')).conversationId;
      await answered(repo, b);
      expect((await repo.conversations()).map((c) => c.id), [b, a]);
      await repo.send(idempotencyKey: newIdempotencyKey(), message: 'A davomi', conversationId: a);
      await answered(repo, a);
      final list = await repo.conversations();
      expect(list.map((c) => c.id), [a, b]);
      expect(list.first.lastMessage, isNotNull);
    });

    test('isolation: another user\'s conversation is 404 and never extended', () async {
      final owner = await registered();
      final ownerRepo = StylistRepository(owner.client);
      final id = (await ownerRepo.send(idempotencyKey: newIdempotencyKey(), message: 'Maxfiy savol')).conversationId;
      await answered(ownerRepo, id);
      final stranger = await registered();
      final repo = StylistRepository(stranger.client);
      expect(await attempt(() => repo.conversation(id)), failureWith(ApiErrorCode.notFound, 404));
      expect(
        await attempt(() => repo.send(idempotencyKey: newIdempotencyKey(), message: 'Begona', conversationId: id)),
        failureWith(ApiErrorCode.notFound, 404),
      );
      expect((await ownerRepo.conversation(id)).messages, hasLength(2), reason: 'owner untouched');
      expect(await repo.conversations(), isEmpty, reason: 'no conversation is created for the sender');
    });

    test('an unknown conversation id → 404; nothing is created', () async {
      final d = await registered();
      final repo = StylistRepository(d.client);
      expect(
        await attempt(
          () => repo.send(idempotencyKey: newIdempotencyKey(), message: 'Salom', conversationId: 'does-not-exist-123'),
        ),
        failureWith(ApiErrorCode.notFound, 404),
      );
      expect(await repo.conversations(), isEmpty);
    });

    test('lost answer → a confirmed re-send of the same text returns the stored answer (no duplicate)', () async {
      final d = await registered();
      final c = appRun(d);
      c.listen(chatControllerProvider(newChatKey), (_, _) {});
      final chat = c.read(chatControllerProvider(newChatKey).notifier);
      await chat.send('Birinchi');
      await chatAnswered(c);
      d.apiAdapter.loseResponse = (o) => o.method == 'POST' && o.uri.path == _chatPath;
      expect(await chat.send('Ikkinchi'), SendResult.unknown);
      d.apiAdapter.loseResponse = null;
      expect(await chat.send('Ikkinchi', confirmResend: true), SendResult.sent);
      final id = c.read(chatControllerProvider(newChatKey)).conversationId!;
      final stored = (await answered(StylistRepository(d.client), id)).messages;
      expect(stored.where((m) => m.fromUser).map((m) => m.content), ['Birinchi', 'Ikkinchi'], reason: 'stored once');
      expect(stored, hasLength(4));
    });

    test('over-long message: the app refuses it before sending; the server rejects it too (400)', () async {
      final d = await registered();
      expect(StylistLimits.validMessage('a' * 2001), isNull);
      final c = appRun(d);
      c.listen(chatControllerProvider(newChatKey), (_, _) {});
      expect(await c.read(chatControllerProvider(newChatKey).notifier).send('a' * 2001), SendResult.invalid);
      expect(d.apiAdapter.counts[_chatPath], isNull);
      final raw = await attempt(
        () => StylistRepository(d.client).send(idempotencyKey: newIdempotencyKey(), message: 'a' * 2001),
      );
      expect(raw, failureWith(ApiErrorCode.validationError, 400));
      expect((await StylistRepository(d.client).conversations()), isEmpty, reason: 'nothing stored');
    });

    test('lost answer → unknown; refresh shows the server transcript; nothing re-sent', () async {
      final d = await registered();
      final c = appRun(d);
      c.listen(chatControllerProvider(newChatKey), (_, _) {});
      final chat = c.read(chatControllerProvider(newChatKey).notifier);
      await chat.send('Birinchi');
      await chatAnswered(c);
      d.apiAdapter.loseResponse = (o) => o.method == 'POST' && o.uri.path == _chatPath;
      expect(await chat.send('Ikkinchi'), SendResult.unknown);
      d.apiAdapter.loseResponse = null;
      await answered(StylistRepository(d.client), c.read(chatControllerProvider(newChatKey)).conversationId!);
      await chat.refresh();
      final s = c.read(chatControllerProvider(newChatKey));
      expect(s.messages.map((m) => m.role), [
        'user',
        'assistant',
        'user',
        'assistant',
      ], reason: 'the server did store it');
      expect(s.messages[2].content, 'Ikkinchi');
      expect(s.resendNeedsConfirmation, isTrue);
      expect(d.apiAdapter.counts[_chatPath], 2, reason: 'no automatic re-send');
    });

    test('expired access token: refresh, then the message is re-sent once', () async {
      final d = await registered();
      final s = d.stored!;
      final e = Device(
        kv: MemorySecureStore()
          ..put(
            SessionTokens(
              user: s.user,
              accessToken: s.accessToken,
              accessTokenExpiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
              refreshToken: s.refreshToken,
              refreshTokenExpiresAt: s.refreshTokenExpiresAt,
              sessionExpiresAt: s.sessionExpiresAt,
            ),
          ),
      );
      await e.session.restore();
      await Future<void>.delayed(const Duration(seconds: 11));
      final r = await StylistRepository(e.client).send(idempotencyKey: newIdempotencyKey(), message: 'Salom');
      expect(e.refreshCalls, 1);
      expect(e.apiAdapter.counts[_chatPath], 2, reason: '401, then the re-sent message');
      expect(
        (await answered(StylistRepository(e.client), r.conversationId)).messages,
        hasLength(2),
        reason: 'stored once',
      );
    });
  });
}
