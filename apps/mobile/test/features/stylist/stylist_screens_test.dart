import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/app_policy/app_policy.dart';
import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:atlas_mobile/core/widgets/outfit_composition.dart';
import 'package:atlas_mobile/core/widgets/round_icon_button.dart';
import 'package:atlas_mobile/features/stylist/presentation/chat_view.dart';
import 'package:atlas_mobile/features/stylist/presentation/conversations_screen.dart';
import 'package:atlas_mobile/features/stylist/presentation/stylist_screen.dart';
import 'package:atlas_mobile/features/stylist/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'stylist_fixtures.dart';

class StylistApp {
  StylistApp(this.tester);
  final WidgetTester tester;
  final h = SessionHarness(stored: livePair(1));
  late final ProviderContainer container;
  GoRouter get router => container.read(routerProvider);

  /// The clock of the feature switches' recheck.
  DateTime clock = DateTime.utc(2026, 12, 7, 10);

  /// The server's conversation c1. A sent message is stored there and
  /// answered at once ([acceptAs] `answered`, the answer [answer]) or waits
  /// until [answerAll] or [failAll]. [chatReplies] answer the next sends
  /// instead (null: accept).
  final c1 = [
    messageJson('m0', 'user', 'Salom'),
    messageJson('m1', 'assistant', 'Assalomu alaykum!', createdAt: '2026-10-05T10:01:00.000Z'),
  ];
  final chatReplies = <FakeReply?>[];
  String acceptAs = 'answered';
  String answer = 'Ko‘k shim va oq ko‘ylak mos keladi.';
  var _accepted = 0;

  FakeReply _accept(SentRequest r) {
    if (chatReplies.isNotEmpty) {
      if (chatReplies.removeAt(0) case final reply?) return reply;
    }
    final text = (jsonDecode(r.bodyText) as Map<String, Object?>)['message']! as String;
    final n = ++_accepted;
    final at = '2026-10-05T10:${10 + n}:00.000Z';
    c1.add(messageJson('u$n', 'user', text, state: acceptAs, createdAt: at));
    if (acceptAs == 'answered') c1.add(messageJson('a$n', 'assistant', answer, createdAt: at));
    return JsonReply(202, sentJson('c1', messageId: 'u$n', content: text, replyState: acceptAs));
  }

  /// The server prepared every waiting answer.
  void answerAll() {
    for (final (i, m) in c1.indexed.toList().reversed) {
      if (m['replyState'] != 'answering') continue;
      m['replyState'] = 'answered';
      c1.insert(i + 1, messageJson('a-${m['id']}', 'assistant', answer));
    }
  }

  /// The server gave up on every waiting answer.
  void failAll() {
    for (final m in c1) {
      if (m['replyState'] == 'answering') m['replyState'] = 'failed';
    }
  }

  Future<void> start({String at = AtlasRoutes.stylist}) async {
    h.backend.handlers.putIfAbsent(
      P.conversations,
      () =>
          (_) => JsonReply(200, conversationsJson(const ['c1', 'c2'])),
    );
    h.backend.handlers['${P.conversations}/c1'] = (_) => JsonReply(
      200,
      conversationOf('c1', [
        for (final m in c1) {...m},
      ]),
    );
    h.backend.handlers[P.chat] = _accept;
    h.backend.handlers.putIfAbsent(
      _version,
      () =>
          (_) => JsonReply(200, _versionJson(stylist: true)),
    );
    container = ProviderContainer(
      overrides: [...appOverrides(h), featureSwitchesClockProvider.overrideWithValue(() => clock)],
    );
    addTearDown(container.dispose);
    unawaited(h.session.restore());
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AtlasApp()));
    await settle();
    router.go(at);
    await settle();
  }

  Future<void> settle() async {
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
    }
  }

  Future<void> tap(Finder f) async {
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await settle();
  }

  Future<void> openNewChat() => tap(find.byKey(const Key('stylist.new')));

  /// "Suhbatlar", the list of conversations.
  Future<void> openList() async {
    await tap(find.byKey(const Key('stylist.chats')));
    await tester.pump(const Duration(seconds: 1));
    await settle();
  }

  /// Picks the conversation [id] on the list.
  Future<void> pick(String id) async {
    await tap(find.byKey(Key('stylist.conversation.$id')));
    await tester.pump(const Duration(seconds: 1));
    await settle();
  }

  /// Reads the conversation on screen again (coming back to it does this).
  Future<void> readAgain() async {
    unawaited(container.read(chatControllerProvider(container.read(stylistChatProvider)!).notifier).refresh());
    await settle();
  }

  Future<void> type(String text) async {
    await tester.enterText(find.byKey(const Key('chat.input')), text);
    await tester.pump();
  }

  String draft() => tester.widget<TextField>(find.byKey(const Key('chat.input'))).controller!.text;

  void switchOff() => container.read(featureSwitchesProvider.notifier).switchedOff(AppFeature.stylist);

  bool newChatEnabled() =>
      tester.widget<RoundIconButton>(find.byKey(const Key('stylist.new'), skipOffstage: false)).onPressed != null;

  bool sendEnabled() => tester.widget<InkWell>(find.byKey(const Key('chat.send'))).onTap != null;

  /// Writable: neither disabled nor read-only.
  bool inputEnabled() {
    final field = tester.widget<TextField>(find.byKey(const Key('chat.input')));
    return (field.enabled ?? true) && !field.readOnly;
  }
}

const _version = '/api/v1/app/version';

Map<String, Object?> _versionJson({required bool stylist}) => {
  'minimumVersion': null,
  'features': {'stylist': stylist, 'colorProfile': true},
};

void main() {
  testWidgets('the tab opens on the latest conversation; "Suhbatlar" lists the recent ones and a tap shows one', (
    tester,
  ) async {
    final app = StylistApp(tester);
    app.h.backend.handlers['${P.conversations}/c2'] = (_) =>
        JsonReply(200, conversationJson('c2', const [('user', 'Ikkinchi suhbat')]));
    await app.start();
    expect(find.byType(ChatView), findsOneWidget);
    expect(find.text('Assalomu alaykum!'), findsOneWidget);
    await app.openList();
    expect(find.byType(ConversationsScreen), findsOneWidget);
    expect(find.text('Oxirgi xabar c1'), findsOneWidget);
    await app.pick('c2');
    expect(find.byType(ConversationsScreen), findsNothing);
    expect(find.text('Ikkinchi suhbat'), findsOneWidget);
    // It stays the one shown when the user comes back to the tab.
    app.router.go(AtlasRoutes.home);
    await app.settle();
    app.router.go(AtlasRoutes.stylist);
    await app.settle();
    expect(find.text('Ikkinchi suhbat'), findsOneWidget);
  });

  testWidgets('words not sent yet stay with their conversation', (tester) async {
    final app = StylistApp(tester);
    app.h.backend.handlers['${P.conversations}/c2'] = (_) =>
        JsonReply(200, conversationJson('c2', const [('user', 'Ikkinchi suhbat')]));
    await app.start();
    await app.type('Yozilgan gap');
    await app.openList();
    await app.pick('c2');
    expect(find.text('Ikkinchi suhbat'), findsOneWidget);
    expect(find.text('Yozilgan gap'), findsNothing);
  });

  testWidgets('a message on its way: neither another conversation nor a new one until it is answered for', (
    tester,
  ) async {
    final app = StylistApp(tester);
    await app.start();
    final gate = app.h.backend.gates[P.chat] = Gate();
    await app.type('Salom yana');
    await app.tap(find.byKey(const Key('chat.send')));
    bool on(String k) => tester.widget<RoundIconButton>(find.byKey(Key(k))).onPressed != null;
    expect((on('stylist.new'), on('stylist.chats')), (false, false));
    gate.open();
    await app.settle();
    expect((on('stylist.new'), on('stylist.chats')), (true, true));
  });

  testWidgets('the list could not be read: the error with a retry, and a new conversation can still be started', (
    tester,
  ) async {
    final app = StylistApp(tester);
    app.h.backend.handlers[P.conversations] = (_) => JsonReply(500, errorBody('INTERNAL'));
    await app.start();
    expect(find.byType(ChatView), findsNothing);
    expect(find.text('Qayta urinish'), findsOneWidget);
    await app.openNewChat();
    expect(find.byKey(const Key('chat.empty')), findsOneWidget);
    expect(app.inputEnabled(), isTrue);
  });

  testWidgets('chat: a long conversation builds only the messages in view; the newest shows', (tester) async {
    final app = StylistApp(tester);
    await app.start();
    final messages = [for (var i = 0; i < 120; i++) (i.isEven ? 'user' : 'assistant', 'Xabar $i')];
    final json = conversationJson('c1', messages);
    final start = DateTime.utc(2026, 10, 5, 10);
    for (final (i, m) in ((json['conversation']! as Map)['messages']! as List).indexed) {
      (m as Map)['createdAt'] = start.add(Duration(minutes: i)).toIso8601String();
    }
    app.h.backend.handlers['${P.conversations}/c1'] = (_) => JsonReply(200, json);
    await app.readAgain();
    expect(find.text('Xabar 119'), findsOneWidget);
    final built = find.textContaining(RegExp(r'^Xabar \d+$'), skipOffstage: false).evaluate().length;
    expect(built, lessThan(40), reason: 'every message was built, not only those in view');
    expect(find.text('Xabar 0', skipOffstage: false), findsNothing);
  });

  testWidgets('list: a failed refresh keeps the conversations and says so, with a retry', (tester) async {
    final app = StylistApp(tester);
    await app.start();
    await app.openList();
    final ok = app.h.backend.handlers[P.conversations]!;
    app.h.backend.handlers[P.conversations] = (_) => JsonReply(500, errorBody('INTERNAL'));
    unawaited(app.container.read(conversationListProvider.notifier).refresh());
    await app.settle();
    expect(find.byKey(const Key('stylist.conversation.c1')), findsOneWidget);
    expect(find.byKey(const Key('refreshFailed')), findsOneWidget);
    app.h.backend.handlers[P.conversations] = ok;
    await app.tap(find.byKey(const Key('refreshFailed.retry')));
    expect(find.byKey(const Key('refreshFailed')), findsNothing);
  });

  testWidgets('no conversations yet: a new one is open; the empty list leads back to it', (tester) async {
    final app = StylistApp(tester);
    app.h.backend.handlers[P.conversations] = (_) => JsonReply(200, conversationsJson(const []));
    await app.start();
    expect(find.byKey(const Key('chat.empty')), findsOneWidget);
    await app.openList();
    expect(find.byKey(const Key('stylist.empty')), findsOneWidget);
    await app.tap(find.text('Suhbat boshlash'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byKey(const Key('chat.empty')), findsOneWidget);
  });

  testWidgets('list: offline state', (tester) async {
    final app = StylistApp(tester);
    app.h.network.online = false;
    app.h.backend.handlers[P.conversations] = (_) => TransportFailure(DioExceptionType.connectionError);
    await app.start();
    expect(find.text('Internet aloqasi yo‘q', skipOffstage: false), findsWidgets);
  });

  testWidgets('chat: send → the message at once → typing → answer; the draft clears on confirmation; disclosure', (
    tester,
  ) async {
    final app = StylistApp(tester)..acceptAs = 'answering';
    await app.start();
    await app.openNewChat();
    expect(find.byKey(const Key('chat.disclosure')), findsOneWidget);
    expect(find.textContaining('eslab qolishi mumkin'), findsOneWidget);
    app.h.backend.gates[P.chat] = Gate();
    await app.type('Bugun nima kiyay?');
    await app.tap(find.byKey(const Key('chat.send')));
    expect(find.byKey(const Key('chat.pending')), findsOneWidget);
    expect(find.byKey(const Key('chat.typing')), findsNothing, reason: 'nothing is answered before it is stored');
    expect(app.draft(), 'Bugun nima kiyay?', reason: 'kept until the server confirms');
    app.h.backend.gates[P.chat]!.open();
    await app.settle();
    expect(find.byKey(const Key('chat.pending')), findsNothing);
    expect(find.text('Bugun nima kiyay?'), findsOneWidget);
    expect(find.byKey(const Key('chat.typing')), findsOneWidget, reason: 'the answer is being prepared');
    expect(app.draft(), isEmpty);
    await app.type('Yana');
    expect(app.sendEnabled(), isFalse, reason: 'one answer at a time');
    app.answerAll();
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.text('Ko‘k shim va oq ko‘ylak mos keladi.'), findsOneWidget);
    expect(find.byKey(const Key('chat.typing')), findsNothing);
    expect(app.sendEnabled(), isTrue);
    expect((jsonDecode(app.h.backend.to(P.chat).single.bodyText) as Map).containsKey('event'), isFalse);
  });

  testWidgets('chat: an answer that failed → "Javob olinmadi" and Qayta urinish asks again', (tester) async {
    final app = StylistApp(tester)..acceptAs = 'answering';
    await app.start();
    await app.type('Kecha nima kiydim?');
    await app.tap(find.byKey(const Key('chat.send')));
    app.failAll();
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byKey(const Key('chat.typing')), findsNothing);
    expect(find.byKey(const Key('chat.unanswered')), findsOneWidget);
    expect(find.text('Javob olinmadi'), findsOneWidget);
    final semantics = tester.ensureSemantics();
    expect(
      tester.getSemantics(find.byKey(const Key('chat.unansweredText'))),
      isSemantics(isLiveRegion: true, label: 'Javob olinmadi'),
      reason: 'announced: the answer failed while the conversation is open',
    );
    semantics.dispose();
    expect(app.sendEnabled(), isFalse, reason: 'the composer is empty');
    app.h.backend.handlers[P.retry('u1')] = (_) {
      app.c1.last['replyState'] = 'answering';
      return JsonReply(202, sentJson('c1', messageId: 'u1', content: 'Kecha nima kiydim?'));
    };
    await app.tap(find.byKey(const Key('chat.retry')));
    expect(app.h.backend.calls(P.retry('u1')), 1);
    expect(find.byKey(const Key('chat.unanswered')), findsNothing);
    expect(find.byKey(const Key('chat.typing')), findsOneWidget);
    app.answerAll();
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.text('Ko‘k shim va oq ko‘ylak mos keladi.'), findsOneWidget);
  });

  testWidgets('chat: the reads refused for good → a notice; refreshing shows the answer', (tester) async {
    final app = StylistApp(tester)..acceptAs = 'answering';
    await app.start();
    await app.type('Kecha nima kiydim?');
    await app.tap(find.byKey(const Key('chat.send')));
    final read = app.h.backend.handlers['${P.conversations}/c1']!;
    app.h.backend.handlers['${P.conversations}/c1'] = (_) => JsonReply(403, errorBody('FORBIDDEN'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byKey(const Key('chat.followStopped')), findsOneWidget);
    expect(find.text('Javob holatini bilib bo‘lmadi. Suhbatni yangilang.'), findsOneWidget);
    app.h.backend.handlers['${P.conversations}/c1'] = read;
    app.answerAll();
    await app.tap(find.byKey(const Key('chat.followRefresh')));
    expect(find.byKey(const Key('chat.followStopped')), findsNothing);
    expect(find.text('Ko‘k shim va oq ko‘ylak mos keladi.'), findsOneWidget);
  });

  testWidgets('chat: a refused Qayta urinish shows its reason; an earlier failed message offers none', (tester) async {
    final app = StylistApp(tester);
    app.c1
      ..add(messageJson('u1', 'user', 'Birinchi', state: 'failed'))
      ..add(messageJson('u2', 'user', 'Ikkinchi', state: 'failed'));
    await app.start();
    expect(find.byKey(const Key('chat.unanswered')), findsNWidgets(2));
    expect(find.byKey(const Key('chat.retry')), findsOneWidget, reason: 'only the last message');
    final semantics = tester.ensureSemantics();
    // The list is built newest first: order the two by their place on screen.
    final [earlier, last] = [
      for (final e in find.byKey(const Key('chat.unansweredText')).evaluate())
        find.byWidgetPredicate((w) => identical(w, e.widget)),
    ]..sort((a, b) => tester.getTopLeft(a).dy.compareTo(tester.getTopLeft(b).dy));
    expect(
      tester.getSemantics(earlier),
      isSemantics(isLiveRegion: false, label: 'Javob olinmadi'),
      reason: 'an earlier failed message is not announced again',
    );
    expect(tester.getSemantics(last), isSemantics(isLiveRegion: true, label: 'Javob olinmadi'));
    semantics.dispose();
    app.h.backend.handlers[P.retry('u2')] = (_) => JsonReply(429, errorBody('AI_QUOTA_EXCEEDED'));
    await app.tap(find.byKey(const Key('chat.retry')));
    expect(find.byKey(const Key('chat.retryFailed')), findsOneWidget);
    expect(find.textContaining('limiti tugadi'), findsOneWidget);
    expect(
      tester
          .widgetList<Semantics>(
            find.descendant(of: find.byKey(const Key('chat.retryFailed')), matching: find.byType(Semantics)),
          )
          .any((w) => w.properties.liveRegion ?? false),
      isTrue,
      reason: 'announced: the result of Qayta urinish',
    );
    expect(find.byKey(const Key('chat.retry')), findsOneWidget, reason: 'still offered');
  });

  testWidgets('new chat: a suggestion fills the composer; nothing is sent before Send', (tester) async {
    final app = StylistApp(tester);
    await app.start();
    await app.openNewChat();
    expect(find.byKey(const Key('chat.empty')), findsOneWidget);
    await app.tap(find.byKey(const Key('chat.suggestion.0')));
    expect(app.draft(), 'Bugun ishga nima kiyay?');
    expect(find.text('23 / 2000'), findsNothing, reason: 'the counter appears only near the limit');
    expect(app.h.backend.calls(P.chat), 0);
  });

  testWidgets('chat: counter; over 2000 characters → Send disabled, nothing sent', (tester) async {
    final app = StylistApp(tester);
    await app.start();
    await app.openNewChat();
    await app.type('a' * 2001);
    expect(find.text('2001 / 2000'), findsOneWidget);
    expect(tester.widget<InkWell>(find.byKey(const Key('chat.send'))).onTap, isNull);
    await app.type('a' * 2000);
    expect(tester.widget<InkWell>(find.byKey(const Key('chat.send'))).onTap, isNotNull);
    expect(app.h.backend.calls(P.chat), 0);
  });

  testWidgets('chat: 4xx → error, the draft stays', (tester) async {
    final app = StylistApp(tester);
    await app.start();
    await app.openNewChat();
    app.chatReplies.add(JsonReply(400, errorBody('VALIDATION_ERROR')));
    await app.type('Salom');
    await app.tap(find.byKey(const Key('chat.send')));
    expect(find.byKey(const Key('chat.failed')), findsOneWidget);
    expect(app.draft(), 'Salom');
  });

  testWidgets('chat: lost answer → unknown banner; refresh shows the server; re-send asks and warns', (tester) async {
    final app = StylistApp(tester);
    await app.start();
    app.chatReplies.add(TransportFailure(DioExceptionType.receiveTimeout));
    await app.type('Kecha nima kiydim?');
    await app.tap(find.byKey(const Key('chat.send')));
    expect(find.byKey(const Key('chat.unknown')), findsOneWidget);
    final semantics = tester.ensureSemantics();
    expect(
      tester.getSemantics(
        find.text('Javob kelmadi. Xabar serverga yetib bordimi — noma’lum. Matningiz saqlanib qoldi.'),
      ),
      isSemantics(
        isLiveRegion: true,
        label: 'Javob kelmadi. Xabar serverga yetib bordimi — noma’lum. Matningiz saqlanib qoldi.',
      ),
      reason: 'announced: the result of the send',
    );
    semantics.dispose();
    expect(app.draft(), 'Kecha nima kiydim?');
    app.h.backend.handlers['${P.conversations}/c1'] = (_) => JsonReply(
      200,
      conversationJson('c1', const [
        ('user', 'Salom'),
        ('assistant', 'Assalomu alaykum!'),
        ('user', 'Kecha nima kiydim?'),
        ('assistant', 'Serverdagi javob'),
      ]),
    );
    await app.tap(find.byKey(const Key('chat.refreshFromServer')));
    expect(find.text('Serverdagi javob'), findsOneWidget);
    expect(find.byKey(const Key('chat.unknown')), findsNothing);
    expect(app.draft(), 'Kecha nima kiydim?', reason: 'the user decides');
    await app.tap(find.byKey(const Key('chat.send')));
    expect(find.textContaining('ikki marta'), findsOneWidget);
    await app.tap(find.text('Bekor qilish'));
    expect(app.h.backend.calls(P.chat), 1);
    await app.tap(find.byKey(const Key('chat.send')));
    await app.tap(find.byKey(const Key('chat.confirmResend')));
    expect(app.h.backend.calls(P.chat), 2);
  });

  testWidgets('chat: a lost answer in a NEW chat offers the conversation list', (tester) async {
    final app = StylistApp(tester);
    await app.start();
    await app.openNewChat();
    app.chatReplies.add(TransportFailure(DioExceptionType.connectionError));
    await app.type('Salom');
    await app.tap(find.byKey(const Key('chat.send')));
    expect(find.byKey(const Key('chat.openList')), findsOneWidget);
    await app.tap(find.byKey(const Key('chat.openList')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(ConversationsScreen), findsOneWidget);
  });

  testWidgets('Home: the stylist card opens the Stylist tab', (tester) async {
    final app = StylistApp(tester);
    await app.start(at: AtlasRoutes.home);
    await tester.scrollUntilVisible(
      find.byKey(const Key('home.stylist')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await app.tap(find.byKey(const Key('home.stylist')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(app.router.state.uri.path, AtlasRoutes.stylist);
    expect(find.byType(StylistScreen), findsOneWidget);
    expect(find.byType(ChatView), findsOneWidget);
  });

  group('P1.4: the stylist switched off', () {
    testWidgets('while the stylist screen shows, it comes back by itself (asked every 30 s)', (tester) async {
      final app = StylistApp(tester);
      await app.start();
      app.switchOff();
      await app.settle();
      expect(app.newChatEnabled(), isFalse);
      app.clock = app.clock.add(const Duration(seconds: 30));
      await tester.pump(const Duration(seconds: 30));
      await app.settle();
      expect(app.h.backend.calls(_version), 1);
      expect(find.byKey(const Key('chat.disabled')), findsNothing);
      expect(app.newChatEnabled(), isTrue);
      await tester.pump(const Duration(seconds: 60));
      await app.settle();
      expect(app.h.backend.calls(_version), 1, reason: 'nothing is asked while it is on');
    });

    testWidgets('the stylist tab in the background asks nothing; back in front, it asks at once', (tester) async {
      final app = StylistApp(tester);
      await app.start();
      app.switchOff();
      await app.settle();
      app.router.go(AtlasRoutes.home);
      await app.settle();
      app.clock = app.clock.add(const Duration(seconds: 90));
      await tester.pump(const Duration(seconds: 90));
      await app.settle();
      expect(app.h.backend.calls(_version), 0, reason: 'the tab stays alive but is not showing');

      app.router.go(AtlasRoutes.stylist);
      await app.settle();
      expect(app.h.backend.calls(_version), 1);
      expect(app.newChatEnabled(), isTrue);
    });

    testWidgets('Home\'s stylist card while off: the chat shows the notice, nothing can be written', (tester) async {
      final app = StylistApp(tester);
      await app.start(at: AtlasRoutes.home);
      app.switchOff();
      // Home builds its cards lazily: the stylist card is at the bottom.
      await tester.scrollUntilVisible(
        find.byKey(const Key('home.stylist')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await app.tap(find.byKey(const Key('home.stylist')));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(find.byType(ChatView), findsOneWidget);
      expect(find.byKey(const Key('chat.disabled')), findsOneWidget);
      expect(app.inputEnabled(), isFalse);
      expect(app.sendEnabled(), isFalse);
    });

    testWidgets('a send refused FEATURE_DISABLED: the notice, nothing writable, the draft kept, the history readable', (
      tester,
    ) async {
      final app = StylistApp(tester);
      await app.start();
      app.chatReplies.add(JsonReply(503, errorBody('FEATURE_DISABLED')));
      await app.type('Salom');
      await app.tap(find.byKey(const Key('chat.send')));
      expect(find.byKey(const Key('chat.disabled')), findsOneWidget);
      expect(find.text('Bu bo‘lim vaqtincha ishlamayapti.'), findsOneWidget, reason: 'said once, not also as an error');
      expect(find.byKey(const Key('chat.failed')), findsNothing);
      expect(find.byKey(const Key('chat.unknown')), findsNothing);
      expect(app.draft(), 'Salom');
      expect(app.sendEnabled(), isFalse);
      expect(app.inputEnabled(), isFalse);
      final field = tester.widget<TextField>(find.byKey(const Key('chat.input')));
      expect(field.enabled, isNot(false), reason: 'read-only, not disabled: the draft can be copied');
      expect(field.readOnly, isTrue);
      expect(find.text('Assalomu alaykum!'), findsOneWidget);
      expect(app.h.backend.calls(P.chat), 1);

      expect(app.newChatEnabled(), isFalse);
      await app.openList();
      await app.pick('c1');
      expect(find.text('Assalomu alaykum!'), findsOneWidget, reason: 'conversations are still read');
    });

    testWidgets('the tab opened while off asks the server at once (30 s after the last answer)', (tester) async {
      final app = StylistApp(tester);
      await app.start(at: AtlasRoutes.home);
      app.switchOff();
      await app.settle();
      app.clock = app.clock.add(const Duration(seconds: 30));
      app.router.go(AtlasRoutes.stylist);
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(app.h.backend.calls(_version), 1);
      expect(find.byKey(const Key('chat.disabled')), findsNothing);
      expect(app.inputEnabled(), isTrue);
    });

    testWidgets('nothing is asked while the app is not in front; back in front, it asks at once', (tester) async {
      final app = StylistApp(tester);
      await app.start();
      app.switchOff();
      await app.settle();
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      app.clock = app.clock.add(const Duration(seconds: 90));
      await tester.pump(const Duration(seconds: 90));
      await app.settle();
      expect(app.h.backend.calls(_version), 0);

      for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await app.settle();
      expect(app.h.backend.calls(_version), 1);
      expect(app.newChatEnabled(), isTrue);
    });

    testWidgets('a new chat while off: the notice, the suggestions do nothing', (tester) async {
      final app = StylistApp(tester);
      await app.start();
      await app.openNewChat();
      app.switchOff();
      await app.settle();
      expect(find.byKey(const Key('chat.disabled')), findsOneWidget);
      await app.tap(find.byKey(const Key('chat.suggestion.0')));
      expect(app.draft(), isEmpty);
      expect(app.inputEnabled(), isFalse);
      expect(app.h.backend.calls(P.chat), 0);
    });

    testWidgets(
      'switched on again: a refresh of the list asks the server (at most every 30 s) and the stylist is back',
      (tester) async {
        final app = StylistApp(tester);
        await app.start();
        expect(app.h.backend.calls(_version), 0, reason: 'nothing is asked while it is on');
        app.switchOff();
        await app.settle();
        expect(app.newChatEnabled(), isFalse);

        unawaited(app.container.read(conversationListProvider.notifier).refresh());
        await app.settle();
        expect(app.h.backend.calls(_version), 0, reason: 'just learned: not asked again within 30 s');

        app.clock = app.clock.add(const Duration(seconds: 30));
        unawaited(app.container.read(conversationListProvider.notifier).refresh());
        await app.settle();
        expect(app.h.backend.calls(_version), 1);
        expect(find.byKey(const Key('chat.disabled')), findsNothing);
        expect(app.newChatEnabled(), isTrue);
      },
    );
  });

  for (final (name, size, scale) in [
    ('small phone', const Size(320, 568), 1.0),
    ('small phone, large text', const Size(320, 568), 1.6),
    ('2× text', const Size(375, 667), 2.0),
  ]) {
    testWidgets('layouts hold ($name): list, chat with a long answer, unknown banner', (tester) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final app = StylistApp(tester);
      await app.start();
      expect(tester.takeException(), isNull);
      await app.openNewChat();
      app
        ..answer = 'Uzun javob. ' * 120
        ..chatReplies.addAll([null, TransportFailure(DioExceptionType.receiveTimeout)]);
      await app.type('Salom');
      await app.tap(find.byKey(const Key('chat.send')));
      expect(tester.takeException(), isNull);
      await app.type('Yana');
      await app.tap(find.byKey(const Key('chat.send')));
      expect(find.byKey(const Key('chat.unknown')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('layouts hold ($name): an answer that failed, Qayta urinish and its refusal', (tester) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final app = StylistApp(tester);
      app.c1.add(messageJson('u1', 'user', 'Uzun savol. ' * 40, state: 'failed'));
      app.h.backend.handlers[P.retry('u1')] = (_) => JsonReply(429, errorBody('RATE_LIMITED'));
      await app.start();
      expect(find.byKey(const Key('chat.retry')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await app.tap(find.byKey(const Key('chat.retry')));
      expect(find.byKey(const Key('chat.retryFailed')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    // Its date carries the year, so it is the longest one the row shows.
    testWidgets('layouts hold ($name): a conversation of an earlier year', (tester) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final app = StylistApp(tester);
      app.h.backend.handlers[P.conversations] = (_) =>
          JsonReply(200, conversationsJson(['c1'], updatedAt: '2020-11-28T07:00:00.000Z'));
      await app.start();
      await app.openList();
      final row = find.byKey(const Key('stylist.conversation.c1'));
      final title = find.descendant(of: row, matching: find.text('Suhbat c1'));
      final date = find.descendant(of: row, matching: find.text('28-noyabr, 2020'));
      expect(date, findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(title).width, greaterThanOrEqualTo(tester.getSize(row).width * 0.3));
    });

    testWidgets('layouts hold ($name): the stylist switched off, list and chat', (tester) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final app = StylistApp(tester);
      await app.start();
      app.switchOff();
      await app.settle();
      expect(find.byKey(const Key('chat.disabled')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await app.openList();
      expect(tester.takeException(), isNull);
      await app.pick('c1');
      expect(find.byKey(const Key('chat.disabled')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  group('G2: the clothes an answer names', () {
    Future<StylistApp> openWith(
      WidgetTester tester,
      List<(String, String)> messages,
      Map<int, (List<Map<String, Object?>>, Map<String, Object?>)> shown,
    ) async {
      final app = StylistApp(tester);
      await app.start();
      app.h.backend.handlers['${P.conversations}/c1'] = (_) =>
          JsonReply(200, conversationJson('c1', messages, shown: shown));
      await app.readAgain();
      return app;
    }

    Future<StylistApp> openOutfit(WidgetTester tester, {bool canSave = true, String? saved}) => openWith(
      tester,
      const [('user', 'Nima kiyay?'), ('assistant', 'Shu obraz.')],
      {1: (outfitItemsJson(), answerOutfitJson(canSave: canSave, saved: saved))},
    );

    testWidgets(
      'an answer shows its outfit as one picture, read by the clothes\' names; "Saqlash", "Ko‘rish" and the quick replies',
      (tester) async {
        await openOutfit(tester);
        final picture = tester.widget<OutfitComposition>(
          find.descendant(of: find.byKey(const Key('chat.clothes.m1')), matching: find.byType(OutfitComposition)),
        );
        expect(picture.semanticLabel, 'Oq futbolka, To‘q ko‘k jinsi, Oq krossovka');
        expect(picture.pieces, hasLength(3));
        expect(find.byKey(const Key('chat.save.m1')), findsOneWidget);
        expect(find.text('Saqlash'), findsOneWidget);
        expect(find.byKey(const Key('chat.view.m1')), findsOneWidget);
        for (final label in ['Boshqa variant', 'Rasmiyroq', 'Issiqroq']) {
          expect(find.text(label), findsOneWidget);
        }
      },
    );

    testWidgets('saving shows "Saqlandi"; "Ko‘rish" opens the outfit, no second save', (tester) async {
      final app = await openOutfit(tester);
      app.h.backend.script(P.answerOutfit('m1'), [JsonReply(201, savedOutfitJson('o-1'))]);
      await app.tap(find.byKey(const Key('chat.save.m1')));
      expect(app.h.backend.calls(P.answerOutfit('m1')), 1);
      expect(find.byKey(const Key('chat.save.m1')), findsNothing);
      expect(find.text('Saqlandi'), findsOneWidget);
      await app.tap(find.byKey(const Key('chat.view.m1')));
      expect(app.router.state.uri.path, AtlasRoutes.outfitDetail('o-1'));
      expect(app.h.backend.calls(P.answerOutfit('m1')), 1);
    });

    testWidgets('"Ko‘rish" on an answer that is not saved saves its outfit first; refused, it stays with the reason', (
      tester,
    ) async {
      final app = await openOutfit(tester);
      app.h.backend.script(P.answerOutfit('m1'), [
        JsonReply(500, errorBody('INTERNAL')),
        JsonReply(201, savedOutfitJson('o-1')),
      ]);
      await app.tap(find.byKey(const Key('chat.view.m1')));
      expect(app.router.state.uri.path, AtlasRoutes.stylist);
      expect(find.byKey(const Key('chat.saveFailed.m1')), findsOneWidget);
      await app.tap(find.byKey(const Key('chat.view.m1')));
      expect(app.router.state.uri.path, AtlasRoutes.outfitDetail('o-1'));
    });

    testWidgets('a saved answer says "Saqlandi" when the conversation is opened again', (tester) async {
      await openOutfit(tester, canSave: false, saved: 'o-9');
      expect(find.text('Saqlandi'), findsOneWidget);
      expect(find.byKey(const Key('chat.save.m1')), findsNothing);
    });

    testWidgets('offline: the reason, and the button saves on a retry', (tester) async {
      final app = await openOutfit(tester);
      app.h.backend.script(P.answerOutfit('m1'), [
        TransportFailure(DioExceptionType.connectionError),
        JsonReply(200, savedOutfitJson('o-1')),
      ]);
      await app.tap(find.byKey(const Key('chat.save.m1')));
      final failed = find.byKey(const Key('chat.saveFailed.m1'));
      // The reason once, as the app words it for an unreachable server.
      expect(
        tester.widget<Text>(failed).data,
        'Lookly serveriga ulanib bo‘lmadi. Birozdan so‘ng qayta urinib ko‘ring.',
      );
      // Announced: the spinner stops and the reason is read out.
      expect(
        tester
            .widgetList<Semantics>(find.ancestor(of: failed, matching: find.byType(Semantics)))
            .any((w) => w.properties.liveRegion ?? false),
        isTrue,
      );
      await app.tap(find.byKey(const Key('chat.save.m1')));
      expect(find.byKey(const Key('chat.saveFailed.m1')), findsNothing);
      expect(find.text('Saqlandi'), findsOneWidget);
    });

    testWidgets('clothes that are no outfit: the pictures, no save button', (tester) async {
      await openOutfit(tester, canSave: false);
      expect(find.byKey(const Key('chat.clothes.m1')), findsOneWidget);
      expect(find.byKey(const Key('chat.save.m1')), findsNothing);
      expect(find.text('Saqlandi'), findsNothing);
    });

    testWidgets('an answer without clothes shows no pictures, no button and no quick replies', (tester) async {
      await openWith(tester, const [('user', 'Salom'), ('assistant', 'Assalomu alaykum!')], const {});
      expect(find.byKey(const Key('chat.clothes.m1')), findsNothing);
      expect(find.byKey(const Key('chat.quickReplies')), findsNothing);
    });

    testWidgets('quick replies: only under the newest answer, and only when it shows clothes', (tester) async {
      await openWith(
        tester,
        const [('user', 'Nima kiyay?'), ('assistant', 'Shu obraz.'), ('user', 'Rahmat'), ('assistant', 'Arzimaydi!')],
        {1: (outfitItemsJson(), answerOutfitJson(canSave: true))},
      );
      expect(find.byKey(const Key('chat.clothes.m1')), findsOneWidget);
      expect(find.byKey(const Key('chat.quickReplies')), findsNothing);
    });

    testWidgets('a quick reply sends its words as a message; hidden while the user types', (tester) async {
      final app = await openOutfit(tester);
      await app.type('O‘zim yozaman');
      expect(find.byKey(const Key('chat.quickReplies')), findsNothing);
      await app.type('');
      expect(find.byKey(const Key('chat.quickReplies')), findsOneWidget);
      await app.tap(find.text('Rasmiyroq'));
      expect((jsonDecode(app.h.backend.to(P.chat).single.bodyText) as Map)['message'], 'Shuni rasmiyroq qilib bering');
      expect(app.draft(), isEmpty);
    });

    testWidgets('quick replies are hidden while the stylist is switched off; saving still works', (tester) async {
      final app = await openOutfit(tester);
      app.switchOff();
      await app.settle();
      expect(find.byKey(const Key('chat.quickReplies')), findsNothing);
      expect(find.byKey(const Key('chat.save.m1')), findsOneWidget);
    });

    testWidgets('back from the outfit, the chat shows what changed there (here: it was deleted)', (tester) async {
      final app = await openOutfit(tester);
      app.h.backend.script(P.answerOutfit('m1'), [JsonReply(201, savedOutfitJson('o-1'))]);
      await app.tap(find.byKey(const Key('chat.save.m1')));
      app.h.backend.handlers['${P.outfits}/o-1'] = (_) => JsonReply(404, errorBody('NOT_FOUND'));
      app.h.backend.handlers['${P.conversations}/c1'] = (_) => JsonReply(
        200,
        conversationJson(
          'c1',
          const [('user', 'Nima kiyay?'), ('assistant', 'Shu obraz.')],
          shown: {1: (outfitItemsJson(), answerOutfitJson(canSave: true))},
        ),
      );
      await app.tap(find.byKey(const Key('chat.view.m1')));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(find.byType(ChatView), findsOneWidget);
      expect(find.byKey(const Key('chat.save.m1')), findsOneWidget);
      expect(find.text('Saqlandi'), findsNothing);
    });

    testWidgets('while one answer is saved, the other answers\' buttons wait', (tester) async {
      final app = await openWith(
        tester,
        const [('user', 'Nima kiyay?'), ('assistant', 'Shu obraz.'), ('user', 'Yana?'), ('assistant', 'Bu ham.')],
        {
          1: (outfitItemsJson(), answerOutfitJson(canSave: true)),
          3: (outfitItemsJson(), answerOutfitJson(canSave: true)),
        },
      );
      final gate = app.h.backend.gates[P.answerOutfit('m3')] = Gate();
      app.h.backend.script(P.answerOutfit('m3'), [JsonReply(201, savedOutfitJson('o-3'))]);
      await app.tap(find.byKey(const Key('chat.save.m3')));
      final other = tester.widget<LooklyPillButton>(find.byKey(const Key('chat.save.m1'), skipOffstage: false));
      expect(other.onPressed, isNull);
      gate.open();
      await app.settle();
      expect(
        tester.widget<LooklyPillButton>(find.byKey(const Key('chat.save.m1'), skipOffstage: false)).onPressed,
        isNotNull,
      );
    });
  });
}
