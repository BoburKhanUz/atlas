import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/core/app_policy/app_policy.dart';
import 'package:atlas_mobile/core/app_policy/feature_switches.dart';
import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/contact_code/contact_code_flow.dart' show contactCodeClockProvider;
import 'package:atlas_mobile/core/links/link_launcher.dart';
import 'package:atlas_mobile/core/logging/app_log.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/session/auth_state.dart';
import 'package:atlas_mobile/core/session/local_user_data.dart';
import 'package:atlas_mobile/core/session/providers.dart';
import 'package:atlas_mobile/core/weather/data/city_store.dart';
import 'package:atlas_mobile/core/widgets/code_boxes.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:atlas_mobile/core/widgets/state_views.dart';
import 'package:atlas_mobile/features/profile/providers.dart';
import 'package:dio/dio.dart' show DioExceptionType;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../../support/sign_in_app.dart' show phoneCodeJson, versionJson, versionPath;
import 'profile_fixtures.dart';
import 'profile_screens_test.dart' show ProfileApp;

/// Profile's "Telegram" (docs/plan/TG-telegram-bot.md, TG3) on the real app
/// with a server that keeps the link and its settings.

final _stored = LocalUserData.telegramLinkKey('u1');
final _url = Uri.parse('https://t.me/lookly_bot?start=ln_secret-1');
final _bot = Uri.parse('https://t.me/lookly_bot');
final _lost = TransportFailure(DioExceptionType.receiveTimeout);
final _failed = JsonReply(500, errorBody('INTERNAL'));
final _tooMany = JsonReply(429, errorBody('RATE_LIMITED'), headers: {'retry-after': '45'});

Finder _key(String k) => find.byKey(Key(k));

class _App {
  _App(this.tester) : app = ProfileApp(tester);
  final WidgetTester tester;
  final ProfileApp app;

  FakeBackend get b => app.h.backend;

  /// What the server holds: null when nothing is linked.
  Map<String, Object?>? notices;
  bool blocked = false;
  bool canUnlink = true;
  bool on = true;
  bool morningOffered = true;
  String? botUrl = '$_bot';

  DateTime clock = DateTime.utc(2026, 12, 29, 10);
  final opened = <Uri>[];
  bool linksOpen = true;

  /// Whether the linking was stored each time a link was opened.
  final keptWhenOpened = <bool>[];

  Map<String, Object?> _account() => profileTelegramJson(
    settings: notices,
    blocked: blocked,
    canUnlink: canUnlink,
    botUrl: botUrl,
    newSignIn: on,
    premium: on,
    garmentAnalysis: on,
    morningOutfit: on && morningOffered,
  );

  JsonReply answer() => JsonReply(200, _account());

  /// The server's own rules, unless a test puts a reply in their place.
  FakeReply link() {
    notices = telegramNoticesJson();
    return answer();
  }

  FakeReply save(SentRequest r) {
    if (notices == null) return JsonReply(409, errorBody('CONFLICT'));
    notices = (jsonDecode(r.bodyText) as Map).cast<String, Object?>();
    return answer();
  }

  FakeReply unlink() {
    notices = null;
    return answer();
  }

  Future<void> start({bool open = true, FakeReply? version, String? at = AtlasRoutes.profile}) async {
    b.handlers[versionPath] = (_) => version ?? JsonReply(200, versionJson(telegramOn: true, noticesOn: on));
    b.handlers.putIfAbsent(
      P.profileTelegram,
      () =>
          (r) => r.method == 'DELETE' ? unlink() : answer(),
    );
    b.handlers[P.telegramLink] = (_) => JsonReply(200, telegramLinkStartJson());
    b.handlers[P.telegramLinkVerify] = (_) => link();
    b.handlers[P.telegramNotifications] = save;
    await app.start(
      at: at,
      realUpdateCheck: true,
      overrides: [
        contactCodeClockProvider.overrideWithValue(() => clock),
        featureSwitchesClockProvider.overrideWithValue(() => clock),
        linkLauncherProvider.overrideWithValue((link) async {
          opened.add(link);
          keptWhenOpened.add(attempt != null);
          return linksOpen;
        }),
      ],
    );
    if (open) await openPage();
  }

  Future<void> openPage() async {
    app.router.push(AtlasRoutes.profileTelegram).ignore();
    await settle();
  }

  Future<void> settle() async {
    await app.settle();
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
  }

  Future<void> press(String key) => app.open(_key(key));

  /// On the code step.
  Future<void> startLinking() async {
    await start();
    await press('telegram.link');
    expect(_key('code.field'), findsOneWidget);
  }

  Future<void> sendCode([String code = '482913']) async {
    await tester.enterText(_key('code.field'), code);
    await settle();
  }

  /// Types the code, which sends it, and leaves its request waiting.
  Future<Gate> sendCodeAndWait() async {
    final gate = b.gates[P.telegramLinkVerify] = Gate();
    await tester.enterText(_key('code.field'), '482913');
    await tester.pump(const Duration(milliseconds: 50));
    return gate;
  }

  /// Presses [key] and leaves its request waiting for the gate.
  Future<Gate> pressAndWait(String key, String path) async {
    final gate = b.gates[path] = Gate();
    await tester.ensureVisible(_key(key));
    await tester.pump();
    await tester.tap(_key(key));
    await tester.pump(const Duration(milliseconds: 50));
    return gate;
  }

  Future<void> letThrough(Gate gate, String path) async {
    b.gates.remove(path);
    gate.open();
    await settle();
  }

  Future<void> comeBack({Duration after = Duration.zero}) async {
    clock = clock.add(after);
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await settle();
  }

  String get path => app.router.routerDelegate.currentConfiguration.last.matchedLocation;
  String? get attempt => app.h.kv.values[_stored];
  bool isOn(String notice) => tester.widget<Switch>(_key('telegram.notice.$notice')).value;
  Map<String, Object?> lastSaved() =>
      (jsonDecode(b.to(P.telegramNotifications).last.bodyText) as Map).cast<String, Object?>();
  int get reads => b.to(P.profileTelegram).where((r) => r.method == 'GET').length;
}

/// The phone ended the app; it starts again with what the storage holds.
Future<_App> _restart(_App old, {Duration after = const Duration(minutes: 1), bool on = true}) async {
  await old.tester.pumpWidget(const SizedBox());
  final t = _App(old.tester)
    ..clock = old.clock.add(after)
    ..on = on;
  t.app.h.kv.values[_stored] = old.attempt!;
  await t.start(open: false, at: null);
  await t.settle();
  return t;
}

void main() {
  setUpAll(loadAppFonts);

  group('the profile\'s row', () {
    Future<void> toRow(_App t) async {
      await t.tester.scrollUntilVisible(_key('profile.signInMethods'), 200, scrollable: find.byType(Scrollable).first);
      await t.tester.pump();
    }

    testWidgets('says whether one is linked, and opens the page', (tester) async {
      final t = _App(tester);
      await t.start(open: false);
      await toRow(t);
      expect(find.descendant(of: _key('profile.telegram'), matching: find.text('Ulanmagan')), findsOneWidget);
      await t.press('profile.telegram');
      expect(t.path, AtlasRoutes.profileTelegram);
      t.notices = telegramNoticesJson();
      await t.comeBack();
      await t.press('telegram.back');
      expect(find.descendant(of: _key('profile.telegram'), matching: find.text('Ulangan')), findsOneWidget);
    });

    testWidgets('switched off: hidden, unless one is linked', (tester) async {
      final t = _App(tester)..on = false;
      await t.start(open: false);
      await toRow(t);
      expect(_key('profile.telegram'), findsNothing);
      t.notices = telegramNoticesJson();
      unawaited(t.app.container.read(telegramLinkProvider.notifier).refresh());
      await t.settle();
      expect(_key('profile.telegram'), findsOneWidget);
    });
  });

  group('reading it', () {
    testWidgets('failed: said so, and "Qayta urinish" loads it', (tester) async {
      final t = _App(tester);
      t.b.handlers[P.profileTelegram] = (_) => _failed;
      await t.start();
      expect(_key('telegram.loadError'), findsOneWidget);
      t.b.handlers[P.profileTelegram] = (_) => t.answer();
      await t.app.open(find.text('Qayta urinish'));
      expect(_key('telegram.link'), findsOneWidget);
    });

    testWidgets('offline: the offline page', (tester) async {
      final t = _App(tester);
      t.b.handlers[P.profileTelegram] = (_) => TransportFailure(DioExceptionType.connectionError);
      await t.start(open: false);
      t.app.h.network.online = false;
      await t.openPage();
      expect(_key('telegram.link'), findsNothing);
      expect(find.byType(OfflineStateView), findsOneWidget);
    });

    testWidgets('read again on opening; when that fails what was known stays', (tester) async {
      final t = _App(tester)..notices = telegramNoticesJson();
      await t.start(open: false);
      final before = t.reads;
      t.b.handlers[P.profileTelegram] = (_) => _failed;
      await t.openPage();
      expect(t.reads, before + 1);
      expect(find.text('Ulangan'), findsOneWidget);
      expect(_key('refreshFailed'), findsOneWidget);
    });

    testWidgets('the start check failed: the page asks which switches are on', (tester) async {
      final t = _App(tester);
      await t.start(open: false, version: _failed);
      t.b.handlers[versionPath] = (_) => JsonReply(200, versionJson(noticesOn: true));
      t.clock = t.clock.add(FeatureSwitches.recheckEvery);
      await t.openPage();
      expect(tester.widget<LooklyPillButton>(find.byType(LooklyPillButton).last).onPressed, isNotNull);
    });
  });

  group('linking', () {
    testWidgets('the link is kept, then opened in Telegram; the right code links, told so', (tester) async {
      final t = _App(tester);
      await t.start();
      expect(find.text('Hisobga yangi kirish'), findsOneWidget);
      await t.press('telegram.link');
      expect(t.opened, [_url]);
      expect(t.keptWhenOpened, [true]);
      expect(t.attempt, contains('ln_secret-1'));
      expect(find.text('Telegramdagi kodni yozing'), findsOneWidget);
      await t.press('telegram.open');
      expect(t.opened, [_url, _url]);
      expect(t.b.calls(P.telegramLink), 1);

      await t.sendCode();
      expect(jsonDecode(t.b.to(P.telegramLinkVerify).single.bodyText), {'code': '482913'});
      expect(find.text('Telegram ulandi.'), findsOneWidget);
      expect(find.text('2026-yil 2-oktabr kuni ulangan'), findsOneWidget);
      expect(t.attempt, isNull);
      expect(t.path, AtlasRoutes.profileTelegram);
    });

    testWidgets('two quick taps: one linking', (tester) async {
      final t = _App(tester);
      await t.start();
      final gate = await t.pressAndWait('telegram.link', P.telegramLink);
      await tester.tap(_key('telegram.link'), warnIfMissed: false);
      await tester.pump();
      await t.letThrough(gate, P.telegramLink);
      expect(t.b.calls(P.telegramLink), 1);
      expect(t.opened, [_url]);
    });

    testWidgets('left while it is asked for: the answer is dropped', (tester) async {
      final t = _App(tester);
      await t.start();
      final gate = await t.pressAndWait('telegram.link', P.telegramLink);
      t.app.container.read(telegramLinkFlowProvider.notifier).discard();
      await t.letThrough(gate, P.telegramLink);
      expect(t.opened, isEmpty);
      expect(t.attempt, isNull);
      expect(_key('telegram.link'), findsOneWidget);
    });

    testWidgets('the page left while it is asked for: Telegram does not open', (tester) async {
      final t = _App(tester);
      await t.start();
      final gate = await t.pressAndWait('telegram.link', P.telegramLink);
      await tester.tap(_key('telegram.back'));
      await tester.pump(const Duration(seconds: 1));
      await t.letThrough(gate, P.telegramLink);
      expect(t.path, AtlasRoutes.profile);
      expect(t.opened, isEmpty);
      expect(t.attempt, isNull);
    });

    for (final url in [
      'http://t.me/lookly_bot?start=ln_a',
      'https://evil.example/lookly_bot?start=ln_a',
      'https://t.me@evil.example/?start=ln_a',
      'https://t.me/lookly_bot?start=attempt',
      'https://t.me/lookly_bot',
    ]) {
      testWidgets('an answer that is no linking in Telegram ($url) is never opened', (tester) async {
        final t = _App(tester);
        await t.start();
        t.b.handlers[P.telegramLink] = (_) => JsonReply(200, {'url': url, 'expiresInSeconds': 900});
        await t.press('telegram.link');
        expect(t.opened, isEmpty);
        expect(t.attempt, isNull);
        expect(_key('telegram.error'), findsOneWidget);
      });
    }

    testWidgets('not started (a busy server): said above the button, which works again', (tester) async {
      final t = _App(tester);
      await t.start();
      t.b.handlers[P.telegramLink] = (_) => _failed;
      await t.press('telegram.link');
      expect(_key('telegram.error'), findsOneWidget);
      t.b.handlers[P.telegramLink] = (_) => JsonReply(200, telegramLinkStartJson());
      await t.press('telegram.link');
      expect(_key('code.field'), findsOneWidget);
    });

    testWidgets('started too often: how long to wait', (tester) async {
      final t = _App(tester);
      await t.start();
      t.b.handlers[P.telegramLink] = (_) => _tooMany;
      await t.press('telegram.link');
      expect(find.descendant(of: _key('telegram.error'), matching: find.textContaining('45 soniya')), findsOneWidget);
      expect(t.opened, isEmpty);
    });

    for (final (under, at) in [('Home', AtlasRoutes.home), ('the profile alone', AtlasRoutes.profile)]) {
      testWidgets('the app moves the user away while it is asked for, the page opened over $under: given up', (
        tester,
      ) async {
        final t = _App(tester);
        await t.start(at: at, open: false);
        if (at == AtlasRoutes.profile) t.app.router.go(at); // no tabs under it
        await t.settle();
        await t.openPage();
        final gate = await t.pressAndWait('telegram.link', P.telegramLink);
        t.app.router.go(AtlasRoutes.home);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
        await t.letThrough(gate, P.telegramLink);
        expect(t.opened, isEmpty);
        expect(t.attempt, isNull);
      });
    }

    testWidgets('linked on another phone meanwhile: shown as linked', (tester) async {
      final t = _App(tester);
      await t.start();
      t.notices = telegramNoticesJson();
      t.b.handlers[P.telegramLink] = (_) => JsonReply(409, errorBody('TELEGRAM_ALREADY_LINKED'));
      await t.press('telegram.link');
      expect(find.text('Ulangan'), findsOneWidget);
    });

    testWidgets('switched off at the start: said in place, nothing to press', (tester) async {
      final t = _App(tester);
      await t.start();
      t.b.handlers[P.telegramLink] = (_) => JsonReply(503, errorBody('FEATURE_DISABLED'));
      await t.press('telegram.link');
      expect(find.text('Telegramni ulash hozir ishlamayapti.'), findsOneWidget);
      expect(t.path, AtlasRoutes.profileTelegram);
    });

    testWidgets('nothing opens the link: said so, the step stays', (tester) async {
      final t = _App(tester)..linksOpen = false;
      await t.startLinking();
      expect(find.textContaining('Telegram ochilmadi.'), findsOneWidget);
      t.linksOpen = true;
      await t.press('telegram.open');
      expect(find.textContaining('Telegram ochilmadi.'), findsNothing);
    });
  });

  group('the code', () {
    testWidgets('wrong: the server\'s words with the tries left; typing clears them', (tester) async {
      final t = _App(tester);
      await t.startLinking();
      t.b.handlers[P.telegramLinkVerify] = (_) =>
          JsonReply(400, errorBody('PHONE_CODE_INVALID', error: 'Kod noto‘g‘ri. Yana 4 ta urinish qoldi.'));
      await t.sendCode();
      expect(find.text('Kod noto‘g‘ri. Yana 4 ta urinish qoldi.'), findsOneWidget);
      expect(tester.widget<CodeBoxes>(find.byType(CodeBoxes)).rejected, isTrue);
      expect(t.attempt, isNotNull);
      await tester.enterText(_key('code.field'), '4829');
      await tester.pump();
      expect(find.text('Kod noto‘g‘ri. Yana 4 ta urinish qoldi.'), findsNothing);
    });

    testWidgets('fewer than six digits: said, nothing sent', (tester) async {
      final t = _App(tester);
      await t.startLinking();
      await t.sendCode('4829');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await t.settle();
      expect(t.b.calls(P.telegramLinkVerify), 0);
      expect(_key('code.error'), findsOneWidget);
    });

    testWidgets('expired: start again, with a new link', (tester) async {
      final t = _App(tester);
      await t.startLinking();
      t.b.handlers[P.telegramLinkVerify] = (_) => JsonReply(400, errorBody('TELEGRAM_LINK_EXPIRED'));
      await t.sendCode();
      expect(find.text('Bu kod endi yaroqsiz'), findsOneWidget);
      expect(t.attempt, isNull);
      t.b.handlers[P.telegramLink] = (_) => JsonReply(200, telegramLinkStartJson(2));
      await t.press('telegram.again');
      expect(t.attempt, contains('ln_secret-2'));
      expect(_key('code.field'), findsOneWidget);
    });

    testWidgets('another Telegram was linked meanwhile: that one is shown, told so, no success', (tester) async {
      final t = _App(tester);
      await t.startLinking();
      t.b.handlers[P.telegramLinkVerify] = (_) {
        t.link();
        return JsonReply(409, errorBody('TELEGRAM_ALREADY_LINKED'));
      };
      await t.sendCode();
      expect(find.text('Ulangan'), findsOneWidget);
      expect(find.text('Hisobingizga boshqa Telegram ulangan. Avval uni uzing.'), findsOneWidget);
      expect(find.text('Telegram ulandi.'), findsNothing);
      expect(t.attempt, isNull);
      // Unlinked, as it says: there is nothing to say any more.
      await t.press('telegram.unlink');
      await t.press('telegram.confirmUnlink');
      expect(_key('telegram.link'), findsOneWidget);
      expect(_key('telegram.error'), findsNothing);
    });

    testWidgets('too many tries: how long to wait, the linking stays', (tester) async {
      final t = _App(tester);
      await t.startLinking();
      t.b.handlers[P.telegramLinkVerify] = (_) => _tooMany;
      await t.sendCode();
      expect(find.textContaining('45 soniya'), findsOneWidget);
      expect(_key('code.field'), findsOneWidget);
      expect(t.attempt, isNotNull);
    });

    testWidgets('of a Telegram linked to another account: says only that', (tester) async {
      final t = _App(tester);
      await t.startLinking();
      t.b.handlers[P.telegramLinkVerify] = (_) =>
          JsonReply(409, errorBody('TELEGRAM_IN_USE', error: 'aziza@example.com hisobiga ulangan'));
      await t.sendCode();
      expect(find.text('Bu Telegram band'), findsOneWidget);
      expect(
        find.text('Bu Telegram boshqa Lookly hisobiga ulangan. Uni o‘sha hisobda uzing yoki boshqa Telegramni ulang.'),
        findsOneWidget,
      );
      expect(find.textContaining('aziza'), findsNothing);
      expect(t.attempt, isNull);
      await t.press('auth.back');
      expect(_key('telegram.link'), findsOneWidget);
    });

    testWidgets('taken, but its answer lost: the account says it is linked', (tester) async {
      final t = _App(tester);
      await t.startLinking();
      t.b.handlers[P.telegramLinkVerify] = (_) {
        t.link();
        return _lost;
      };
      await t.sendCode();
      expect(find.text('Telegram ulandi.'), findsOneWidget);
      expect(find.text('Ulangan'), findsOneWidget);
      expect(t.attempt, isNull);
    });

    testWidgets('its answer and the account both lost, sent again: the used code is no failure', (tester) async {
      final t = _App(tester);
      await t.startLinking();
      t.b.handlers[P.telegramLinkVerify] = (_) {
        t.link();
        return _lost;
      };
      t.b.handlers[P.profileTelegram] = (_) => _failed;
      await t.sendCode();
      expect(_key('code.error'), findsOneWidget);
      expect(t.attempt, isNotNull);
      t.b.handlers[P.telegramLinkVerify] = (_) => JsonReply(400, errorBody('TELEGRAM_LINK_EXPIRED'));
      t.b.handlers[P.profileTelegram] = (_) => t.answer();
      await t.press('code.submit');
      expect(find.text('Ulangan'), findsOneWidget);
    });

    testWidgets('sent again from the keyboard while it is checked: checked once', (tester) async {
      final t = _App(tester);
      await t.startLinking();
      final gate = await t.sendCodeAndWait();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      // Nor does back leave while it is checked.
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(_key('code.field'), findsOneWidget);
      await t.letThrough(gate, P.telegramLinkVerify);
      expect(t.b.calls(P.telegramLinkVerify), 1);
      expect(find.text('Ulangan'), findsOneWidget);
    });

    testWidgets('back, by the chevron and by the system: how the account stands, nothing kept', (tester) async {
      final t = _App(tester);
      await t.startLinking();
      await t.press('auth.back');
      expect(_key('telegram.link'), findsOneWidget);
      expect(t.attempt, isNull);
      await t.press('telegram.link');
      await tester.binding.handlePopRoute();
      await t.settle();
      expect(t.path, AtlasRoutes.profileTelegram);
      expect(_key('telegram.link'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await t.settle();
      expect(t.path, AtlasRoutes.profile);
    });

    testWidgets('its time passes on the screen, or while Telegram is in front: start again', (tester) async {
      final t = _App(tester);
      await t.startLinking();
      t.clock = t.clock.add(const Duration(minutes: 15));
      await tester.pump(const Duration(minutes: 15));
      expect(find.text('Bu kod endi yaroqsiz'), findsOneWidget);
      await t.press('telegram.again');
      expect(_key('code.field'), findsOneWidget);
      await t.comeBack(after: const Duration(minutes: 16));
      expect(find.text('Bu kod endi yaroqsiz'), findsOneWidget);
      expect(t.attempt, isNull);
    });

    testWidgets('its time passes while the code is checked: the answer still counts', (tester) async {
      final t = _App(tester);
      await t.startLinking();
      final gate = await t.sendCodeAndWait();
      await t.comeBack(after: const Duration(minutes: 16));
      expect(_key('code.field'), findsOneWidget);
      await t.letThrough(gate, P.telegramLinkVerify);
      expect(find.text('Ulangan'), findsOneWidget);
    });

    testWidgets('switched off meanwhile: the linking ends, said in place', (tester) async {
      final t = _App(tester);
      await t.startLinking();
      t.app.container.read(featureSwitchesProvider.notifier).apply(AppFeatures.defaults);
      await t.settle();
      expect(_key('telegram.off'), findsOneWidget);
      expect(t.attempt, isNull);
    });

    testWidgets('each change of step is announced', (tester) async {
      final t = _App(tester);
      await t.start();
      tester.takeAnnouncements();
      await t.press('telegram.link');
      expect(tester.takeAnnouncements().map((a) => a.message), ['Telegramdagi kodni yozing']);
      t.b.handlers[P.telegramLinkVerify] = (_) => JsonReply(400, errorBody('TELEGRAM_LINK_EXPIRED'));
      await t.sendCode();
      expect(tester.takeAnnouncements().map((a) => a.message), contains('Bu kod endi yaroqsiz'));
    });

    testWidgets('signed out: the linking is removed', (tester) async {
      final t = _App(tester);
      await t.startLinking();
      t.b.script(P.logout, [
        JsonReply(200, {'ok': true}),
      ]);
      unawaited(t.app.container.read(sessionControllerProvider).logout());
      await t.settle();
      expect(t.app.container.read(authStateProvider), isA<Unauthenticated>());
      expect(t.attempt, isNull);
      expect(t.app.container.read(telegramLinkFlowProvider).attempt, isNull);
    });

    testWidgets('neither the link nor the code is logged', (tester) async {
      final lines = <String>[];
      final old = debugPrint;
      debugPrint = (m, {wrapWidth}) => lines.add('$m');
      addTearDown(() => debugPrint = old);
      final t = _App(tester);
      await t.startLinking();
      await t.sendCode();
      debugPrint = old;
      AppLog.info('end');
      expect(lines, isNotEmpty);
      expect(lines.where((l) => l.contains('ln_secret') || l.contains('482913')), isEmpty);
    });
  });

  group('the phone ended the app while Telegram was in front', () {
    testWidgets('the code step opens again over the tabs; Telegram does not; the code links', (tester) async {
      final old = _App(tester);
      await old.startLinking();
      final t = await _restart(old);
      expect(t.path, AtlasRoutes.profileTelegram);
      expect(_key('code.field'), findsOneWidget);
      expect(t.opened, isEmpty);
      await t.sendCode();
      expect(find.text('Ulangan'), findsOneWidget);
      await t.press('telegram.back');
      expect(t.path, AtlasRoutes.home);
    });

    testWidgets('its time has passed, or it is off now: the tabs, nothing kept', (tester) async {
      final old = _App(tester);
      await old.startLinking();
      final late = await _restart(old, after: const Duration(minutes: 16));
      expect(late.path, AtlasRoutes.home);
      expect(late.attempt, isNull);
      late.app.h.kv.values[_stored] = jsonEncode({
        'url': '$_url',
        'deadline': late.clock.add(const Duration(minutes: 10)).toIso8601String(),
      });
      final off = await _restart(late, on: false);
      expect(_key('code.field'), findsNothing);
      expect(off.attempt, isNull);
    });
  });

  group('what the bot sends', () {
    testWidgets('only what is offered; a switch shows at once and sends all the fields', (tester) async {
      final t = _App(tester)
        ..notices = telegramNoticesJson()
        ..morningOffered = false;
      await t.start();
      expect(_key('telegram.notice.morningOutfit'), findsNothing);
      expect(_key('telegram.morningNotes'), findsNothing);
      final gate = await t.pressAndWait('telegram.notice.garmentAnalysis', P.telegramNotifications);
      expect(t.isOn('garmentAnalysis'), isTrue);
      await t.letThrough(gate, P.telegramNotifications);
      expect(t.lastSaved(), telegramNoticesJson(garmentAnalysis: true));
      expect(t.isOn('garmentAnalysis'), isTrue);
    });

    testWidgets('quick changes: one request at a time, the last choice wins', (tester) async {
      final t = _App(tester)..notices = telegramNoticesJson();
      await t.start();
      final gate = await t.pressAndWait('telegram.notice.garmentAnalysis', P.telegramNotifications);
      for (final n in ['premium', 'newSignIn', 'garmentAnalysis']) {
        await tester.tap(_key('telegram.notice.$n'));
        await tester.pump();
      }
      expect(t.b.calls(P.telegramNotifications), 1);
      await t.letThrough(gate, P.telegramNotifications);
      expect(t.b.calls(P.telegramNotifications), 2);
      expect(t.notices, telegramNoticesJson(newSignIn: false, premium: false));
      expect([t.isOn('premium'), t.isOn('newSignIn'), t.isOn('garmentAnalysis')], [false, false, false]);
    });

    testWidgets('refused: the switch goes back, told why', (tester) async {
      final t = _App(tester)..notices = telegramNoticesJson();
      await t.start();
      t.b.handlers[P.telegramNotifications] = (_) => JsonReply(429, errorBody('RATE_LIMITED'));
      await t.press('telegram.notice.premium');
      expect(t.isOn('premium'), isTrue);
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('the answer lost after it was saved: no failure', (tester) async {
      final t = _App(tester)..notices = telegramNoticesJson();
      await t.start();
      t.b.handlers[P.telegramNotifications] = (r) {
        t.save(r);
        return _lost;
      };
      await t.press('telegram.notice.premium');
      expect(t.isOn('premium'), isFalse);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a choice made while a lost answer is looked up is sent too', (tester) async {
      final t = _App(tester)..notices = telegramNoticesJson();
      await t.start();
      t.b.handlers[P.telegramNotifications] = (_) => _lost;
      final gate = await t.pressAndWait('telegram.notice.premium', P.profileTelegram);
      await t.app.settle();
      t.b.handlers[P.telegramNotifications] = t.save;
      await tester.tap(_key('telegram.notice.garmentAnalysis'));
      await t.letThrough(gate, P.profileTelegram);
      expect(t.notices, telegramNoticesJson(garmentAnalysis: true));
      expect(t.isOn('garmentAnalysis'), isTrue);
    });

    testWidgets('unlinked on another phone: shown as not linked', (tester) async {
      final t = _App(tester)..notices = telegramNoticesJson();
      await t.start();
      t.notices = null;
      await t.press('telegram.notice.premium');
      expect(_key('telegram.link'), findsOneWidget);
    });

    testWidgets('switched off while kinds are still offered (the bot is down): said so over the switches', (
      tester,
    ) async {
      final t = _App(tester)..notices = telegramNoticesJson();
      await t.start();
      expect(_key('telegram.noNotices'), findsNothing);
      t.app.container.read(featureSwitchesProvider.notifier).apply(AppFeatures.defaults);
      await t.settle();
      expect(_key('telegram.noNotices'), findsOneWidget);
      expect(_key('telegram.notice.premium'), findsOneWidget);
    });

    testWidgets('all of them switched off by the owner: said so, still unlinkable, nothing linked anew', (
      tester,
    ) async {
      final t = _App(tester)
        ..notices = telegramNoticesJson()
        ..on = false;
      await t.start();
      expect(_key('telegram.noNotices'), findsOneWidget);
      expect(find.byType(Switch), findsNothing);
      await t.press('telegram.unlink');
      await t.press('telegram.confirmUnlink');
      expect(find.text('Telegram uzildi.'), findsOneWidget);
      expect(_key('telegram.off'), findsOneWidget);
    });
  });

  group('the morning outfit', () {
    testWidgets('what it needs and that the city is stored is said before it is on', (tester) async {
      final t = _App(tester)..notices = telegramNoticesJson();
      await t.start();
      expect(find.textContaining('poyabzal bo‘lishi kerak'), findsOneWidget);
      expect(find.textContaining('serverimizda saqlanadi'), findsOneWidget);
      expect(_key('telegram.morningTime'), findsNothing);
    });

    testWidgets('on with the city of the app\'s weather; the time and the city can be changed', (tester) async {
      final t = _App(tester)..notices = telegramNoticesJson();
      t.app.h.kv.values[CityStore.keyFor('u1')] = 'samarkand';
      await t.start();
      await t.press('telegram.notice.morningOutfit');
      expect(t.lastSaved(), telegramNoticesJson(morningOutfit: true, morningCity: 'samarkand'));

      await t.press('telegram.morningTime');
      expect(_key('telegram.time.05:00'), findsOneWidget);
      await t.press('telegram.time.06:30');
      expect(t.lastSaved()['morningTime'], '06:30');
      expect(find.text('06:30'), findsOneWidget);

      await t.press('telegram.morningCity');
      await t.press('city.bukhara');
      expect(t.lastSaved()['morningCity'], 'bukhara');
      expect(t.app.h.kv.values[CityStore.keyFor('u1')], 'samarkand', reason: 'the app\'s weather keeps its own city');

      await t.press('telegram.notice.morningOutfit');
      expect(t.lastSaved()['morningCity'], isNull);
      expect(_key('telegram.morningCity'), findsNothing);
    });

    testWidgets('no city chosen yet: asked for; closed without one, it stays off', (tester) async {
      final t = _App(tester)..notices = telegramNoticesJson();
      await t.start();
      await t.press('telegram.notice.morningOutfit');
      expect(_key('city.tashkent'), findsOneWidget);
      await tester.tapAt(const Offset(20, 20));
      await t.settle();
      expect(t.isOn('morningOutfit'), isFalse);
      expect(t.b.calls(P.telegramNotifications), 0);
      await t.press('telegram.notice.morningOutfit');
      await t.press('city.tashkent');
      expect(t.lastSaved()['morningCity'], 'tashkent');
      expect(t.isOn('morningOutfit'), isTrue);
    });
  });

  group('the bot cannot write to the user', () {
    testWidgets('said, with the way to the bot; unblocked there, it goes on coming back', (tester) async {
      final t = _App(tester)
        ..notices = telegramNoticesJson()
        ..blocked = true;
      await t.start();
      // Blocked, or a new bot never started: the server does not say which.
      expect(find.textContaining('Lookly boti sizga yoza olmayapti'), findsOneWidget);
      expect(find.textContaining('bloklagan'), findsNothing);
      await t.press('telegram.openBot');
      expect(t.opened, [_bot]);
      t.blocked = false;
      await t.comeBack();
      expect(_key('telegram.blocked'), findsNothing);
    });

    testWidgets('nothing opens it: said so; an address that is not Telegram\'s has no button', (tester) async {
      final t = _App(tester)
        ..notices = telegramNoticesJson()
        ..blocked = true
        ..linksOpen = false;
      await t.start();
      await t.press('telegram.openBot');
      expect(find.text('Telegram ochilmadi. U telefoningizda borligini tekshiring.'), findsOneWidget);
      t.botUrl = 'https://evil.example/lookly_bot';
      await t.comeBack();
      expect(_key('telegram.blocked'), findsOneWidget);
      expect(_key('telegram.openBot'), findsNothing);
    });
  });

  group('a proof first (AP)', () {
    /// The server refuses [path] until the code of the proof was right.
    void protect(_App t, String path, FakeReply Function(SentRequest) then) {
      var proven = false;
      t.b
        ..handlers[P.methodProof] = ((_) => JsonReply(200, methodProofJson(required: !proven)))
        ..handlers[P.methodProofCode] = ((_) => JsonReply(200, methodProofCodeJson('email', 'eski@test.local')))
        ..handlers[P.methodProofVerify] = ((_) {
          proven = true;
          return JsonReply(200, {'ok': true});
        })
        ..handlers[path] = (r) {
          if (r.method == 'GET' || proven) return then(r);
          return JsonReply(403, errorBody('METHOD_PROOF_REQUIRED'));
        };
    }

    testWidgets('linking: the proof, then Telegram opens by itself', (tester) async {
      final t = _App(tester);
      await t.start();
      protect(t, P.telegramLink, (_) => JsonReply(200, telegramLinkStartJson()));
      await t.press('telegram.link');
      expect(t.path, AtlasRoutes.profileMethodProof);
      expect(t.opened, isEmpty);
      await t.press('methodProof.email');
      await t.sendCode();
      expect(t.path, AtlasRoutes.profileTelegram);
      expect(t.opened, [_url]);
      expect(_key('code.field'), findsOneWidget);
    });

    testWidgets('unlinking: the proof, then it is unlinked; without it, still linked and said why', (tester) async {
      final t = _App(tester)..notices = telegramNoticesJson();
      await t.start();
      protect(t, P.profileTelegram, (r) => r.method == 'DELETE' ? t.unlink() : t.answer());
      await t.press('telegram.unlink');
      await t.press('telegram.confirmUnlink');
      expect(t.path, AtlasRoutes.profileMethodProof);
      await tester.binding.handlePopRoute();
      await t.settle();
      expect(t.path, AtlasRoutes.profileTelegram);
      expect(t.notices, isNotNull);
      expect(find.textContaining('bu siz ekaningizni tasdiqlang'), findsOneWidget);
      expect(_key('telegram.unlink'), findsOneWidget);

      await t.press('telegram.unlink');
      await t.press('telegram.confirmUnlink');
      await t.press('methodProof.email');
      await t.sendCode();
      expect(t.path, AtlasRoutes.profileTelegram);
      expect(t.notices, isNull);
      expect(_key('telegram.link'), findsOneWidget);
    });

    testWidgets('the page was left before the refusal came: nothing opens and nothing hangs', (tester) async {
      final t = _App(tester)..notices = telegramNoticesJson();
      await t.start();
      protect(t, P.profileTelegram, (r) => r.method == 'DELETE' ? t.unlink() : t.answer());
      await t.press('telegram.unlink');
      final gate = await t.pressAndWait('telegram.confirmUnlink', P.profileTelegram);
      t.app.router.pop();
      await tester.pump(const Duration(seconds: 1));
      await t.letThrough(gate, P.profileTelegram);
      expect(t.path, isNot(AtlasRoutes.profileMethodProof));
      await t.openPage();
      expect(_key('telegram.unlink'), findsOneWidget, reason: 'not "unlinking" for ever');
    });
  });

  group('unlinking', () {
    testWidgets('asked first; cancelled, nothing happens; confirmed, told so', (tester) async {
      final t = _App(tester)..notices = telegramNoticesJson();
      await t.start();
      await t.press('telegram.unlink');
      expect(find.text('Telegram uzilsinmi?'), findsOneWidget);
      await t.app.open(find.text('Bekor qilish'));
      expect(t.notices, isNotNull);
      await t.press('telegram.unlink');
      await t.press('telegram.confirmUnlink');
      expect(t.notices, isNull);
      expect(find.text('Telegram uzildi.'), findsOneWidget);
      expect(_key('telegram.link'), findsOneWidget);
    });

    testWidgets('done, but the answer lost: the account says so', (tester) async {
      final t = _App(tester)..notices = telegramNoticesJson();
      await t.start();
      t.b.handlers[P.profileTelegram] = (r) {
        if (r.method != 'DELETE') return t.answer();
        t.unlink();
        return _lost;
      };
      await t.press('telegram.unlink');
      await t.press('telegram.confirmUnlink');
      expect(find.text('Telegram uzildi.'), findsOneWidget);
    });

    testWidgets('failed: still linked, told why', (tester) async {
      final t = _App(tester)..notices = telegramNoticesJson();
      await t.start();
      t.b.handlers[P.profileTelegram] = (r) => r.method == 'DELETE' ? _failed : t.answer();
      await t.press('telegram.unlink');
      await t.press('telegram.confirmUnlink');
      expect(find.text('Ulangan'), findsOneWidget);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(_key('telegram.unlink'), findsOneWidget);
    });

    testWidgets('tried too often: still linked, how long to wait', (tester) async {
      final t = _App(tester)..notices = telegramNoticesJson();
      await t.start();
      t.b.handlers[P.profileTelegram] = (r) => r.method == 'DELETE' ? _tooMany : t.answer();
      await t.press('telegram.unlink');
      await t.press('telegram.confirmUnlink');
      expect(find.text('Ulangan'), findsOneWidget);
      expect(find.textContaining('45 soniya'), findsOneWidget);
    });

    testWidgets('shows that it is under way', (tester) async {
      final t = _App(tester)..notices = telegramNoticesJson();
      await t.start();
      await t.press('telegram.unlink');
      final gate = await t.pressAndWait('telegram.confirmUnlink', P.profileTelegram);
      await tester.pump(const Duration(seconds: 1));
      expect(_key('telegram.unlinking'), findsOneWidget);
      expect(_key('telegram.unlink'), findsNothing);
      await t.letThrough(gate, P.profileTelegram);
      expect(_key('telegram.unlinking'), findsNothing);
      expect(find.text('Telegram uzildi.'), findsOneWidget);
    });

    testWidgets('the only way in: said instead of the action, with the way to add another', (tester) async {
      final t = _App(tester)
        ..notices = telegramNoticesJson()
        ..canUnlink = false;
      await t.start();
      expect(_key('telegram.unlink'), findsNothing);
      expect(_key('telegram.onlySignIn'), findsOneWidget);
      await t.press('telegram.signInMethods');
      expect(t.path, AtlasRoutes.profileSignInMethods);
      t.canUnlink = true;
      await t.press('signInMethods.back');
      expect(_key('telegram.unlink'), findsOneWidget);
    });

    testWidgets('it became the only way meanwhile: refused, told why, and the page says so', (tester) async {
      final t = _App(tester)..notices = telegramNoticesJson();
      await t.start();
      t.canUnlink = false;
      t.b.handlers[P.profileTelegram] = (r) =>
          r.method == 'DELETE' ? JsonReply(409, errorBody('TELEGRAM_LAST_SIGN_IN')) : t.answer();
      await t.press('telegram.unlink');
      await t.press('telegram.confirmUnlink');
      expect(find.textContaining('hisobingizga kira olmay qolasiz'), findsOneWidget);
      expect(_key('telegram.onlySignIn'), findsOneWidget);
    });
  });

  group('changing the number', () {
    Future<_App> at(
      WidgetTester tester,
      String route, {
      required bool linked,
      String? phone,
      bool? verified,
      bool readable = true,
    }) async {
      final t = _App(tester);
      if (!readable) t.b.handlers[P.profileTelegram] = (_) => _failed;
      if (linked) t.notices = telegramNoticesJson();
      t.b.handlers[P.profile] = (_) =>
          JsonReply(200, profileJson(email: 'a@test.local', phone: phone, emailVerified: verified));
      await t.start(open: false);
      t.app.router.push(route).ignore();
      await t.settle();
      return t;
    }

    testWidgets('says that Telegram is unlinked, for another number than the account\'s', (tester) async {
      await at(tester, AtlasRoutes.profilePhone, linked: true, phone: '+998901234567');
      expect(_key('phone.unlinksTelegram'), findsOneWidget);
      await tester.enterText(_key('phone.number'), '90 123 45 67');
      await tester.pump();
      expect(_key('phone.unlinksTelegram'), findsNothing);
    });

    testWidgets('the new number linked: the profile knows that Telegram is not', (tester) async {
      final t = await at(tester, AtlasRoutes.profilePhone, linked: true, phone: '+998901234567');
      t.b.handlers[P.phoneLinkCode] = (_) => JsonReply(200, phoneCodeJson());
      t.b.handlers[P.phoneLinkVerify] = (_) {
        t.notices = null;
        return JsonReply(200, {'phone': '+998935550011'});
      };
      await tester.enterText(_key('phone.number'), '93 555 00 11');
      await t.press('phone.submit');
      await t.sendCode();
      expect(t.app.container.read(telegramLinkProvider).linked, isFalse);
    });

    testWidgets('a reading begun before the change does not bring the link back', (tester) async {
      final t = await at(tester, AtlasRoutes.profilePhone, linked: true, phone: '+998901234567');
      final before = t.answer();
      final gate = Gate();
      var reads = 0;
      t.b.handlers[P.profileTelegram] = (_) async {
        if (reads++ > 0) return t.answer();
        await gate.future;
        return before;
      };
      unawaited(t.app.container.read(telegramLinkProvider.notifier).refresh());
      t.b.handlers[P.phoneLinkCode] = (_) => JsonReply(200, phoneCodeJson());
      t.b.handlers[P.phoneLinkVerify] = (_) {
        t.notices = null;
        return JsonReply(200, {'phone': '+998935550011'});
      };
      await tester.enterText(_key('phone.number'), '93 555 00 11');
      await t.press('phone.submit');
      await t.sendCode();
      expect(t.app.container.read(telegramLinkProvider).linked, isFalse);
      gate.open();
      await t.settle();
      expect(reads, 2);
      expect(t.app.container.read(telegramLinkProvider).linked, isFalse);
    });

    testWidgets('linked on another phone since: read again on opening, and said', (tester) async {
      final t = await at(tester, AtlasRoutes.profile, linked: false, phone: '+998901234567');
      expect(t.app.container.read(telegramLinkProvider).link, isNotNull);
      t.notices = telegramNoticesJson();
      t.app.router.push(AtlasRoutes.profilePhone).ignore();
      await t.settle();
      expect(
        find.text('Yangi raqam ulansa, hozir ulangan Telegram uziladi. Keyin uni qayta ulashingiz mumkin.'),
        findsOneWidget,
      );
    });

    testWidgets('not known whether one is linked: said that it may be unlinked', (tester) async {
      final t = await at(tester, AtlasRoutes.profilePhone, linked: true, phone: '+998901234567', readable: false);
      const hedged =
          'Hisobingizga Telegram ulangan bo‘lsa, yangi raqam ulanganda u uzilishi mumkin. Keyin uni qayta ulashingiz mumkin.';
      expect(find.text(hedged), findsOneWidget);
      t.app.router.pushReplacement(AtlasRoutes.profileEmailConfirm).ignore();
      await t.settle();
      // Confirmed already: it changes nothing here.
      expect(_key('email.takesPhone'), findsNothing);
    });

    for (final (phone, text) in [
      ('+998901234567', 'telefon raqami hisobdan olib tashlanadi, ulangan Telegram ham uzilishi mumkin'),
      (null, 'ulangan Telegram uzilishi mumkin'),
    ]) {
      testWidgets('confirming the address (number: ${phone != null}), Telegram not known: hedged', (tester) async {
        await at(tester, AtlasRoutes.profileEmailConfirm, linked: true, phone: phone, verified: false, readable: false);
        expect(find.textContaining(text), findsOneWidget);
      });
    }

    testWidgets('another address in place of one never confirmed: Telegram may go, the number stays', (tester) async {
      await at(tester, AtlasRoutes.profileEmailConfirm, linked: true, phone: '+998901234567', verified: false);
      await tester.enterText(find.byType(EditableText), 'boshqa@test.local');
      await tester.pump();
      expect(
        find.text(
          'Xavfsizlik uchun email tasdiqlanganda ulangan Telegram uzilishi mumkin. Keyin uni qayta ulashingiz mumkin.',
        ),
        findsOneWidget,
      );
      await tester.enterText(find.byType(EditableText), 'a@test.local');
      await tester.pump();
      expect(find.textContaining('telefon raqami va Telegram'), findsOneWidget);
    });

    testWidgets('another address, no Telegram linked: nothing said', (tester) async {
      await at(tester, AtlasRoutes.profileEmailConfirm, linked: false, phone: '+998901234567', verified: false);
      await tester.enterText(find.byType(EditableText), 'boshqa@test.local');
      await tester.pump();
      expect(_key('email.takesPhone'), findsNothing);
    });

    testWidgets('nothing linked: nothing said', (tester) async {
      await at(tester, AtlasRoutes.profilePhone, linked: false, phone: '+998901234567');
      expect(_key('phone.unlinksTelegram'), findsNothing);
    });

    for (final (phone, text) in [('+998901234567', 'telefon raqami va Telegram'), (null, 'ulangan Telegram uziladi')]) {
      testWidgets('confirming the address (number: ${phone != null}) names Telegram too', (tester) async {
        await at(tester, AtlasRoutes.profileEmailConfirm, linked: true, phone: phone, verified: false);
        expect(find.textContaining(text), findsOneWidget);
      });
    }
  });
}
