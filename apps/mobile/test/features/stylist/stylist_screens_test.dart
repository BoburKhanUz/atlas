import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/app_policy/app_policy.dart';
import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/features/stylist/presentation/chat_screen.dart';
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

  Future<void> start({String at = AtlasRoutes.stylist}) async {
    h.backend.handlers.putIfAbsent(
      P.conversations,
      () =>
          (_) => JsonReply(200, conversationsJson(const ['c1', 'c2'])),
    );
    h.backend.handlers['${P.conversations}/c1'] = (_) =>
        JsonReply(200, conversationJson('c1', const [('user', 'Salom'), ('assistant', 'Assalomu alaykum!')]));
    h.backend.script(P.chat, [JsonReply(200, chatJson('c1'))]);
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

  Future<void> openNewChat() async {
    await tap(find.byKey(const Key('stylist.new')));
    await tester.pump(const Duration(seconds: 1));
    await settle();
  }

  Future<void> type(String text) async {
    await tester.enterText(find.byKey(const Key('chat.input')), text);
    await tester.pump();
  }

  String draft() => tester.widget<TextField>(find.byKey(const Key('chat.input'))).controller!.text;

  void switchOff() => container.read(featureSwitchesProvider.notifier).switchedOff(AppFeature.stylist);

  bool newChatEnabled() =>
      tester.widget<InkWell>(find.byKey(const Key('stylist.new'), skipOffstage: false)).onTap != null;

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
  testWidgets('list: recent conversations; tap opens the chat with its history', (tester) async {
    final app = StylistApp(tester);
    await app.start();
    expect(find.byKey(const Key('stylist.conversation.c1')), findsOneWidget);
    expect(find.text('Oxirgi xabar c1'), findsOneWidget);
    await app.tap(find.byKey(const Key('stylist.conversation.c1')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(ChatScreen), findsOneWidget);
    expect(find.text('Assalomu alaykum!'), findsOneWidget);
  });

  testWidgets('list: a failed refresh keeps the conversations and says so, with a retry', (tester) async {
    final app = StylistApp(tester);
    await app.start();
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

  testWidgets('list: empty state with a start action', (tester) async {
    final app = StylistApp(tester);
    app.h.backend.handlers[P.conversations] = (_) => JsonReply(200, conversationsJson(const []));
    await app.start();
    expect(find.byKey(const Key('stylist.empty')), findsOneWidget);
  });

  testWidgets('list: offline state', (tester) async {
    final app = StylistApp(tester);
    app.h.network.online = false;
    app.h.backend.handlers[P.conversations] = (_) => TransportFailure(DioExceptionType.connectionError);
    await app.start();
    expect(find.text('Internet aloqasi yo‘q', skipOffstage: false), findsWidgets);
  });

  testWidgets('chat: send → typing → answer; the draft clears only after confirmation; summary + disclosure', (
    tester,
  ) async {
    final app = StylistApp(tester);
    await app.start();
    await app.openNewChat();
    expect(find.byKey(const Key('chat.disclosure')), findsOneWidget);
    expect(find.textContaining('eslab qolishi mumkin'), findsOneWidget);
    app.h.backend.gates[P.chat] = Gate();
    await app.type('Bugun nima kiyay?');
    await app.tap(find.byKey(const Key('chat.occasion.work')));
    await app.tap(find.byKey(const Key('chat.send')));
    expect(find.byKey(const Key('chat.typing')), findsOneWidget);
    expect(find.byKey(const Key('chat.pending')), findsOneWidget);
    expect(app.draft(), 'Bugun nima kiyay?', reason: 'kept until the server confirms');
    app.h.backend.gates[P.chat]!.open();
    await app.settle();
    expect(find.text('Ko‘k shim va oq ko‘ylak mos keladi.'), findsOneWidget);
    expect(app.draft(), isEmpty);
    expect(find.byKey(const Key('chat.summary')), findsOneWidget);
    expect((jsonDecode(app.h.backend.to(P.chat).single.bodyText) as Map)['event'], 'work');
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
    app.h.backend.script(P.chat, [JsonReply(400, errorBody('VALIDATION_ERROR'))]);
    await app.type('Salom');
    await app.tap(find.byKey(const Key('chat.send')));
    expect(find.byKey(const Key('chat.failed')), findsOneWidget);
    expect(app.draft(), 'Salom');
  });

  testWidgets('chat: lost answer → unknown banner; refresh shows the server; re-send asks and warns', (tester) async {
    final app = StylistApp(tester);
    await app.start(at: AtlasRoutes.stylistChat('c1'));
    app.h.backend.script(P.chat, [TransportFailure(DioExceptionType.receiveTimeout), JsonReply(200, chatJson('c1'))]);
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
    app.h.backend.script(P.chat, [TransportFailure(DioExceptionType.connectionError)]);
    await app.type('Salom');
    await app.tap(find.byKey(const Key('chat.send')));
    expect(find.byKey(const Key('chat.openList')), findsOneWidget);
    await app.tap(find.byKey(const Key('chat.openList')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(StylistScreen), findsOneWidget);
  });

  testWidgets('Home: "Stilistdan so‘rash" opens a new chat', (tester) async {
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
    expect(find.byType(ChatScreen), findsOneWidget);
    expect(find.text('Yangi suhbat'), findsOneWidget);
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
      expect(find.byKey(const Key('stylist.disabled')), findsNothing);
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

    testWidgets('Home\'s stylist card while off: the new chat shows the notice, nothing can be written', (
      tester,
    ) async {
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
      expect(find.byType(ChatScreen), findsOneWidget);
      expect(find.byKey(const Key('chat.disabled')), findsOneWidget);
      expect(app.inputEnabled(), isFalse);
      expect(app.sendEnabled(), isFalse);
    });

    testWidgets('a send refused FEATURE_DISABLED: the notice, nothing writable, the draft kept, the history readable', (
      tester,
    ) async {
      final app = StylistApp(tester);
      await app.start(at: AtlasRoutes.stylistChat('c1'));
      app.h.backend.script(P.chat, [JsonReply(503, errorBody('FEATURE_DISABLED'))]);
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

      app.router.go(AtlasRoutes.stylist);
      await app.settle();
      expect(find.byKey(const Key('stylist.disabled')), findsOneWidget);
      expect(app.newChatEnabled(), isFalse);
      await app.tap(find.byKey(const Key('stylist.conversation.c1')));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(find.text('Assalomu alaykum!'), findsOneWidget, reason: 'conversations are still read');
    });

    for (final (name, route) in [
      ('a new chat', AtlasRoutes.stylistNew),
      ('a conversation', AtlasRoutes.stylistChat('c1')),
    ]) {
      testWidgets('$name opened while off asks the server at once (30 s after the last answer)', (tester) async {
        final app = StylistApp(tester);
        await app.start();
        app.switchOff();
        await app.settle();
        app.clock = app.clock.add(const Duration(seconds: 30));
        unawaited(app.router.push(route));
        await tester.pump(const Duration(seconds: 1));
        await app.settle();
        expect(find.byType(ChatScreen), findsOneWidget);
        expect(app.h.backend.calls(_version), 1);
        expect(find.byKey(const Key('chat.disabled')), findsNothing);
        expect(app.inputEnabled(), isTrue);
      });
    }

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
      app.switchOff();
      unawaited(app.router.push(AtlasRoutes.stylistNew));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(find.byKey(const Key('chat.disabled')), findsOneWidget);
      await app.tap(find.byKey(const Key('chat.suggestion.0')));
      expect(app.draft(), isEmpty);
      expect(app.inputEnabled(), isFalse);
      expect(app.h.backend.calls(P.chat), 0);
    });

    testWidgets('the empty list while off: the notice, "Suhbat boshlash" disabled', (tester) async {
      final app = StylistApp(tester);
      app.h.backend.handlers[P.conversations] = (_) => JsonReply(200, conversationsJson(const []));
      await app.start();
      app.switchOff();
      await app.settle();
      expect(find.byKey(const Key('stylist.disabled')), findsOneWidget);
      expect(tester.widget<InkWell>(find.byKey(const Key('stylist.start'))).onTap, isNull);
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
        expect(find.byKey(const Key('stylist.disabled')), findsNothing);
        expect(app.newChatEnabled(), isTrue);
      },
    );
  });

  for (final (name, size, scale) in [
    ('small phone', const Size(320, 568), 1.0),
    ('small phone, text cap', const Size(320, 568), 1.6),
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
      app.h.backend.script(P.chat, [
        JsonReply(200, chatJson('c1', answer: 'Uzun javob. ' * 120)),
        TransportFailure(DioExceptionType.receiveTimeout),
      ]);
      await app.type('Salom');
      await app.tap(find.byKey(const Key('chat.send')));
      expect(tester.takeException(), isNull);
      await app.type('Yana');
      await app.tap(find.byKey(const Key('chat.send')));
      expect(find.byKey(const Key('chat.unknown')), findsOneWidget);
      expect(tester.takeException(), isNull);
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
      expect(find.byKey(const Key('stylist.disabled')), findsOneWidget);
      expect(tester.takeException(), isNull);
      // The list builds lazily: scroll down to the conversation.
      await tester.scrollUntilVisible(
        find.byKey(const Key('stylist.conversation.c1')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
      await app.tap(find.byKey(const Key('stylist.conversation.c1')));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(find.byKey(const Key('chat.disabled')), findsOneWidget);
      expect(tester.takeException(), isNull);
      app.router.pop();
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      unawaited(app.router.push(AtlasRoutes.stylistNew));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(find.byKey(const Key('chat.empty')), findsOneWidget);
      expect(find.byKey(const Key('chat.disabled')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
