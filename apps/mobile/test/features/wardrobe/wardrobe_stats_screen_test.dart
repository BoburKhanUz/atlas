import 'dart:async';

import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:atlas_mobile/core/widgets/skeleton.dart' show LoadingView;
import 'package:atlas_mobile/core/widgets/state_views.dart';
import 'package:atlas_mobile/features/auth/presentation/login_screen.dart';
import 'package:atlas_mobile/features/profile/presentation/profile_screen.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/add_item_screen.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/wardrobe_stats_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show RefreshIndicator;

import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../profile/profile_screens_test.dart' show ProfileApp;
import 'wardrobe_stats_test.dart' show statsJson;

/// "Garderob statistikasi" (docs/plan/G1.md), opened from the profile.
/// The statistics of an empty wardrobe.
Map<String, Object?> emptyStatsJson() {
  final body = statsJson(withBalance: false, itemCount: 0);
  final s = body['stats']! as Map<String, Object?>;
  s['savedOutfitCount'] = 0;
  s['colors'] = <Object>[];
  s['categories'] = [
    for (final c in s['categories']! as List) {...(c as Map), 'items': 0},
  ];
  s['season'] = {
    'current': 'winter',
    'fittingItems': 0,
    'missing': ['top', 'bottom', 'shoes', 'outerwear'],
  };
  return body;
}

void main() {
  setUpAll(loadAppFonts);

  Finder key(String k) => find.byKey(Key(k));

  /// Text inside [k] (the same words appear in several cards).
  Finder textIn(String k, String text) => find.descendant(of: key(k), matching: find.text(text));

  Future<ProfileApp> openStats(WidgetTester tester, List<FakeReply> replies, {bool online = true}) async {
    final app = ProfileApp(tester);
    app.h.network.online = online;
    app.h.backend.script(P.wardrobeStats, replies);
    await app.start(at: AtlasRoutes.profileStats);
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    return app;
  }

  Future<void> scrollTo(WidgetTester tester, Finder f) => tester.scrollUntilVisible(
    f,
    200,
    scrollable: find.descendant(of: find.byType(WardrobeStatsScreen), matching: find.byType(Scrollable)).first,
  );

  testWidgets('Profile → Garderob statistikasi opens the page; back returns to the profile', (tester) async {
    final app = ProfileApp(tester);
    app.h.backend.script(P.wardrobeStats, [JsonReply(200, statsJson())]);
    await app.start();
    expect(app.h.backend.calls(P.wardrobeStats), 0, reason: 'nothing is read before the page opens');
    await app.reveal(key('profile.wardrobeStats'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(WardrobeStatsScreen), findsOneWidget);
    expect(find.text('Garderob statistikasi'), findsOneWidget);
    expect(app.h.backend.calls(P.wardrobeStats), 1);
    await app.tap(key('stats.back'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(WardrobeStatsScreen), findsNothing);
    expect(find.byType(ProfileScreen), findsOneWidget);
  });

  testWidgets('the score, its level and parts, the tip, the season, the kinds and the colours', (tester) async {
    await openStats(tester, [JsonReply(200, statsJson())]);
    expect(
      find.descendant(of: key('stats.balance'), matching: find.text('85 /100', findRichText: true)),
      findsOneWidget,
    );
    expect(textIn('stats.balance', 'A’lo'), findsOneWidget);
    expect(textIn('stats.balance', '6 ta kiyim · 2 ta saqlangan obraz'), findsOneWidget);
    for (final (part, label, value) in [
      ('keyKinds', 'Asosiy turlar', '40/40'),
      ('seasons', 'Mavsumlar', '5/20'),
      ('baseColors', 'Bazaviy ranglar', '20/20'),
      ('topsAndBottoms', 'Ko‘ylak va shim nisbati', '20/20'),
    ]) {
      expect(textIn('stats.part.$part', label), findsOneWidget);
      expect(textIn('stats.part.$part', value), findsOneWidget);
    }

    await scrollTo(tester, key('stats.tips'));
    expect(textIn('stats.tips', 'Qish uchun yetishmayapti: poyabzal'), findsOneWidget);

    await scrollTo(tester, key('stats.season'));
    expect(textIn('stats.season', 'Hozir: Qish'), findsOneWidget);
    expect(textIn('stats.season', '5 ta kiyim qishga mos'), findsOneWidget);
    expect(textIn('stats.season', 'Yetishmayapti: poyabzal'), findsOneWidget);

    await scrollTo(tester, key('stats.category.accessory'));
    expect(textIn('stats.category.shirt', 'Ko‘ylaklar'), findsOneWidget);
    expect(textIn('stats.category.shirt', '1 · 17%'), findsOneWidget);
    expect(textIn('stats.category.accessory', '0'), findsOneWidget);

    await scrollTo(tester, key('stats.color.red'));
    expect(textIn('stats.color.white', 'Oq'), findsOneWidget);
    expect(textIn('stats.color.red', 'Qizil'), findsOneWidget);
    expect(textIn('stats.color.red', '1'), findsOneWidget);
  });

  testWidgets('no tips: no tips card', (tester) async {
    final body = statsJson();
    (((body['stats']! as Map)['balance']! as Map))['tips'] = <Object>[];
    await openStats(tester, [JsonReply(200, body)]);
    await scrollTo(tester, key('stats.season'));
    expect(key('stats.tips'), findsNothing);
  });

  testWidgets('below five items: no score, how many more are needed, and the add button', (tester) async {
    await openStats(tester, [JsonReply(200, statsJson(withBalance: false, itemCount: 3))]);
    expect(find.descendant(of: key('stats.balance'), matching: find.text('85 /100', findRichText: true)), findsNothing);
    expect(textIn('stats.balance', 'Baho uchun kamida 5 ta kiyim qo‘shing'), findsOneWidget);
    expect(textIn('stats.balance', '3 / 5'), findsOneWidget);
    await scrollTo(tester, key('stats.season'));
    expect(textIn('stats.season', 'Hozir: Qish'), findsOneWidget);
  });

  testWidgets('the balance is Premium-only (B11): the card says so; no score, no count to reach, no add button', (
    tester,
  ) async {
    final body = statsJson(withBalance: false, itemCount: 40);
    (body['stats']! as Map<String, Object?>)['balanceLocked'] = true;
    await openStats(tester, [JsonReply(200, body)]);
    expect(textIn('stats.balance', 'Bu imkoniyat Premium obunada mavjud.'), findsOneWidget);
    expect(key('stats.premium'), findsOneWidget);
    expect(textIn('stats.balance', 'Baho uchun kamida 5 ta kiyim qo‘shing'), findsNothing);
    expect(textIn('stats.balance', '40 / 5'), findsNothing);
    expect(key('stats.add'), findsNothing, reason: 'more items would not unlock it');
    expect(find.byType(LooklyPillButton), findsNothing, reason: 'no paywall and no way to the payment');
    expect(key('stats.tips'), findsNothing);
    await scrollTo(tester, key('stats.season'));
    expect(textIn('stats.season', 'Hozir: Qish'), findsOneWidget, reason: 'the counts stay free');
  });

  testWidgets('a 403 PREMIUM_REQUIRED says so in place of the page, without a retry', (tester) async {
    final app = await openStats(tester, [JsonReply(403, errorBody('PREMIUM_REQUIRED'))]);
    expect(find.byType(PremiumStateView), findsOneWidget);
    expect(find.text('Bu imkoniyat Premium obunada mavjud.'), findsOneWidget);
    expect(find.byType(ErrorStateView), findsNothing);
    expect(find.text('Qayta urinish'), findsNothing);
    await tester.pump(const Duration(minutes: 1));
    await app.settle();
    expect(app.h.backend.calls(P.wardrobeStats), 1, reason: 'never retried on its own');
  });

  testWidgets('an empty wardrobe says so and offers to add the first item', (tester) async {
    final app = await openStats(tester, [JsonReply(200, emptyStatsJson())]);
    expect(find.byType(EmptyStateView), findsOneWidget);
    expect(find.text('Garderob hali bo‘sh'), findsOneWidget);
    await app.tap(find.text('Kiyim qo‘shish'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(AddItemScreen), findsOneWidget);
  });

  testWidgets('a failed load offers a retry that loads the page', (tester) async {
    final app = await openStats(tester, [
      JsonReply(500, errorBody('INTERNAL', error: 'Server xatosi')),
      JsonReply(200, statsJson()),
    ]);
    expect(find.byType(ErrorStateView), findsOneWidget);
    expect(find.text('Garderob statistikasi'), findsOneWidget, reason: 'the title and the way back stay');
    await app.tap(find.text('Qayta urinish'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(
      find.descendant(of: key('stats.balance'), matching: find.text('85 /100', findRichText: true)),
      findsOneWidget,
    );
    expect(app.h.backend.calls(P.wardrobeStats), 2);
  });

  testWidgets('offline says so', (tester) async {
    await openStats(tester, [TransportFailure(DioExceptionType.connectionError)], online: false);
    expect(find.byType(OfflineStateView), findsOneWidget);
    expect(key('stats.back'), findsOneWidget);
  });

  testWidgets('each opening reads fresh numbers', (tester) async {
    final app = await openStats(tester, [JsonReply(200, statsJson())]);
    app.router.go(AtlasRoutes.profile);
    await app.settle();
    unawaited(app.router.push(AtlasRoutes.profileStats));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(app.h.backend.calls(P.wardrobeStats), 2);
  });

  /// The statistics with another score (a later answer).
  Map<String, Object?> scored(int score) {
    final body = statsJson();
    ((body['stats']! as Map)['balance']! as Map)['score'] = score;
    return body;
  }

  Finder score(int n) => find.descendant(of: key('stats.balance'), matching: find.text('$n /100', findRichText: true));

  Future<void> pullToRefresh(WidgetTester tester, ProfileApp app) async {
    await tester.fling(key('stats.balance'), const Offset(0, 400), 1000);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
  }

  testWidgets('the page shows loading until the answer comes, then the numbers', (tester) async {
    final answer = Completer<FakeReply>();
    final app = ProfileApp(tester);
    app.h.backend.handlers[P.wardrobeStats] = (_) => answer.future;
    await app.start(at: AtlasRoutes.profileStats);
    expect(find.byType(LoadingView), findsOneWidget);
    expect(key('stats.back'), findsOneWidget, reason: 'the way back is there while it loads');
    answer.complete(JsonReply(200, statsJson()));
    await app.settle();
    expect(find.byType(LoadingView), findsNothing);
    expect(score(85), findsOneWidget);
  });

  testWidgets('pull to refresh reads the numbers again', (tester) async {
    final app = await openStats(tester, [JsonReply(200, statsJson()), JsonReply(200, scored(70))]);
    expect(find.byType(RefreshIndicator), findsOneWidget);
    await pullToRefresh(tester, app);
    expect(app.h.backend.calls(P.wardrobeStats), 2);
    expect(score(70), findsOneWidget);
    expect(score(85), findsNothing);
  });

  testWidgets('a failed pull to refresh shows the failure with a retry, and throws nothing', (tester) async {
    final app = await openStats(tester, [
      JsonReply(200, statsJson()),
      JsonReply(500, errorBody('INTERNAL', error: 'Server xatosi')),
      JsonReply(200, scored(70)),
    ]);
    await pullToRefresh(tester, app);
    expect(tester.takeException(), isNull);
    expect(find.byType(ErrorStateView), findsOneWidget);
    await app.tap(find.text('Qayta urinish'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(score(70), findsOneWidget);
    expect(app.h.backend.calls(P.wardrobeStats), 3);
  });

  testWidgets('below five, "Kiyim qo‘shish" opens adding; back on this page the numbers are read again', (
    tester,
  ) async {
    final app = await openStats(tester, [
      JsonReply(200, statsJson(withBalance: false, itemCount: 3)),
      JsonReply(200, statsJson(withBalance: false, itemCount: 4)),
    ]);
    expect(textIn('stats.balance', '3 / 5'), findsOneWidget);
    await app.tap(key('stats.add'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(AddItemScreen), findsOneWidget);
    app.router.pop();
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(WardrobeStatsScreen), findsOneWidget);
    expect(app.h.backend.calls(P.wardrobeStats), 2);
    // Four items now: one item is a quarter of them (of three it was a third).
    expect(textIn('stats.category.shirt', '1 · 25%'), findsOneWidget);
    await tester.drag(find.byType(Scrollable).last, const Offset(0, 2000));
    await app.settle();
    expect(textIn('stats.balance', '4 / 5'), findsOneWidget);
  });

  testWidgets('a level this app does not know: the score stays, without a word for it', (tester) async {
    final body = statsJson();
    ((body['stats']! as Map)['balance']! as Map)['level'] = 'legendary';
    await openStats(tester, [JsonReply(200, body)]);
    expect(score(85), findsOneWidget);
    expect(textIn('stats.balance', 'Baho uchun kamida 5 ta kiyim qo‘shing'), findsNothing);
    expect(textIn('stats.balance', 'legendary'), findsNothing);
  });

  testWidgets('a session that ended sends the user to sign in', (tester) async {
    final app = ProfileApp(tester);
    app.h.backend.script(P.wardrobeStats, [JsonReply(401, errorBody('UNAUTHORIZED'))]);
    app.h.backend.script(P.refresh, [JsonReply(401, errorBody('SESSION_REVOKED'))]);
    await app.start(at: AtlasRoutes.profileStats);
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(WardrobeStatsScreen), findsNothing);
  });

  group('layout', () {
    void expectWhole(WidgetTester tester, String where) {
      final within = find.byType(WardrobeStatsScreen);
      for (final e in find.descendant(of: within, matching: find.byType(RichText)).evaluate()) {
        final p = e.renderObject! as RenderParagraph;
        expect(
          p.size.width,
          greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
          reason: '"${p.text.toPlainText()}" split a word ($where)',
        );
      }
    }

    for (final (w, h, top, bottom, scale) in [
      (390.0, 844.0, 47.0, 34.0, 1.0),
      (390.0, 844.0, 47.0, 34.0, 1.6),
      (320.0, 568.0, 20.0, 0.0, 1.0),
      (320.0, 568.0, 20.0, 0.0, 1.6),
    ]) {
      testWidgets('$w×$h at text $scale, empty: nothing overflows, words stay whole, the action is on screen', (
        tester,
      ) async {
        tester.view.physicalSize = Size(w * 3, h * 3);
        tester.view.devicePixelRatio = 3;
        tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
        tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await openStats(tester, [JsonReply(200, emptyStatsJson())]);
        expect(tester.takeException(), isNull);
        expect(find.byType(EmptyStateView), findsOneWidget);
        expectWhole(tester, 'empty');
        final action = find.text('Kiyim qo‘shish');
        await tester.ensureVisible(action);
        await tester.pump();
        expect(
          tester.getRect(action).bottom,
          lessThanOrEqualTo(h - bottom),
          reason: 'the action clears the home indicator',
        );
      });

      for (final full in [true, false]) {
        testWidgets('$w×$h at text $scale, ${full ? 'scored' : 'below five'}: nothing overflows, words stay whole, '
            'the last card scrolls into view', (tester) async {
          tester.view.physicalSize = Size(w * 3, h * 3);
          tester.view.devicePixelRatio = 3;
          tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
          tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

          await openStats(tester, [JsonReply(200, full ? statsJson() : statsJson(withBalance: false, itemCount: 3))]);
          expect(tester.takeException(), isNull);
          expect(tester.getRect(find.text('Garderob statistikasi')).top, greaterThanOrEqualTo(top));
          expectWhole(tester, 'first screen');
          await scrollTo(tester, key('stats.color.red'));
          await tester.pump();
          expect(tester.takeException(), isNull);
          expectWhole(tester, 'scrolled to the colours');
          final last = tester.getRect(key('stats.color.red'));
          expect(last.bottom, lessThanOrEqualTo(h - bottom), reason: 'the last chip clears the home indicator');
        });
      }
    }
  });
}
