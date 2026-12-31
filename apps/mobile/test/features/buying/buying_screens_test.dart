import 'dart:convert';

import 'package:atlas_mobile/app/home/presentation/home_screen.dart';
import 'package:atlas_mobile/core/app_policy/app_policy.dart';
import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/l10n/l10n.dart';
import 'package:atlas_mobile/core/media/photo_picker.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/subscription/premium_offer_button.dart';
import 'package:atlas_mobile/core/widgets/lookly_notice.dart';
import 'package:atlas_mobile/features/buying/presentation/check_controller.dart';
import 'package:atlas_mobile/features/buying/providers.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/add_item_screen.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/item_detail_screen.dart';
import 'package:dio/dio.dart' show DioExceptionType;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../../support/jpeg_fixtures.dart';
import '../../support/premium_fixtures.dart';
import '../wardrobe/app_harness.dart';
import '../wardrobe/wardrobe_fixtures.dart' show itemJson;
import 'buying_fixtures.dart';

Finder key(String k) => find.byKey(Key(k));

/// The app with the buying check on, its pictures answered.
Future<App> openApp(WidgetTester tester, {bool on = true}) async {
  final app = App(tester);
  for (final id in ['coat1', 'top1', 'bottom1', 'shoes1', 'dress1']) {
    for (final path in ['$id.webp', '${id}_thumb.webp']) {
      app.h.backend.handlers['/api/v1/media/users/u1/$path'] = (_) =>
          BytesReply(200, fixtureBytes('plain_landscape.jpg'));
    }
  }
  await app.start(overrides: [buyingClockProvider.overrideWithValue(() => DateTime.utc(2026, 10, 5, 10))]);
  if (on) switchOn(app);
  await app.settle();
  // Pages that read again later leave no timer behind.
  addTearDown(app.container.dispose);
  return app;
}

void switchOn(App app) => app.container
    .read(featureSwitchesProvider.notifier)
    .apply(const AppFeatures(emailSignIn: true, buyingAdvisor: true));

Future<void> go(App app, String to) async {
  app.router.go(to);
  await app.settle();
  await app.tester.pump(const Duration(seconds: 1));
  await app.settle();
}

Future<App> openCheck(
  WidgetTester tester,
  List<Map<String, Object?>> reads, {
  FakeReply Function(SentRequest)? on,
}) async {
  final app = await openApp(tester);
  app.h.backend.check([for (final r in reads) checkReply(r)], on: on);
  await go(app, AtlasRoutes.check);
  app.router.push(AtlasRoutes.checkItem(checkId)).ignore();
  await app.settle();
  await tester.pump(const Duration(seconds: 1));
  await app.settle();
  return app;
}

/// Closes the app, with what closing sends answered.
Future<void> end(App app) async {
  await app.tester.pumpWidget(const SizedBox.shrink());
  app.container.dispose();
  await app.settle();
}

Iterable<SentRequest> sent(App app, String method, String path) =>
    app.h.backend.to(path).where((r) => r.method == method);

String noticeIn(WidgetTester tester, String k) => tester.widget<LooklyNotice>(key(k)).message;

void main() {
  group('entry points', () {
    testWidgets('Home’s tile and the "+" sheet lead to the check and to adding', (tester) async {
      final app = await openApp(tester);
      await go(app, AtlasRoutes.home);
      await app.reveal(key('home.buying'), screen: HomeScreen);
      await tester.pump(const Duration(seconds: 1));
      expect(key('buying.start'), findsOneWidget);
      await go(app, AtlasRoutes.home);
      await app.tap(key('shell.addItem'));
      expect(key('addSheet'), findsOneWidget);
      await app.tap(key('addSheet.check'));
      expect(key('buying.start'), findsOneWidget);
      await go(app, AtlasRoutes.home);
      await app.tap(key('shell.addItem'));
      await app.tap(key('addSheet.own'));
      expect(find.byType(AddItemScreen), findsOneWidget);
      await end(app);
    });

    testWidgets('switched off: no tile, and "+" adds at once', (tester) async {
      final app = await openApp(tester, on: false);
      await go(app, AtlasRoutes.home);
      await tester.scrollUntilVisible(
        key('home.stylist'),
        150,
        scrollable: find.descendant(of: find.byType(HomeScreen), matching: find.byType(Scrollable)).first,
      );
      expect(key('home.buying'), findsNothing);
      await app.tap(key('shell.addItem'));
      expect(key('addSheet'), findsNothing);
      expect(find.byType(AddItemScreen), findsOneWidget);
      await end(app);
    });
  });

  group('the start page', () {
    testWidgets('shows what is left today and the week’s checks with the canvas’ words', (tester) async {
      final app = await openApp(tester);
      app.h.backend.checks(list: checksReply(recentJson()));
      await go(app, AtlasRoutes.check);
      expect(find.text('Bugun yana 4 ta tekshiruv qoldi'), findsOneWidget);
      expect(find.text('Krem sviter'), findsOneWidget);
      expect(find.text('Kecha'), findsOneWidget);
      expect(find.text('3-oktabr'), findsOneWidget);
      app.h.backend.check([checkReply(skipJson())], id: 'chk-2');
      await app.tap(key('buying.recent.chk-2'));
      expect(key('check.verdict.skip'), findsOneWidget);
      await end(app);
    });

    testWidgets('none left: the buttons rest and the line says when', (tester) async {
      final app = await openApp(tester);
      app.h.backend.checks(list: checksReply(const [], left: 0));
      await go(app, AtlasRoutes.check);
      await app.tap(key('buying.camera'));
      expect(app.picker.calls, isEmpty);
      expect(find.descendant(of: key('buying.left'), matching: find.textContaining('Bugungi')), findsOneWidget);
      await end(app);
    });

    testWidgets('switched off: old checks stay readable, no photo is taken', (tester) async {
      final app = await openApp(tester, on: false);
      app.h.backend.checks(list: checksReply(recentJson()));
      await go(app, AtlasRoutes.check);
      expect(key('buying.off'), findsOneWidget);
      expect(key('buying.camera'), findsNothing);
      expect(key('buying.recent.chk-2'), findsOneWidget);
      await end(app);
    });

    testWidgets('the list not read: says so and reads again', (tester) async {
      final app = await openApp(tester);
      app.h.backend.checks(list: refusal(500, 'INTERNAL_ERROR'));
      await go(app, AtlasRoutes.check);
      expect(key('buying.recent.failed'), findsOneWidget);
      app.h.backend.checks(list: checksReply(recentJson()));
      await app.tap(key('buying.recent.retry'));
      expect(key('buying.recent.chk-2'), findsOneWidget);
      await end(app);
    });
  });

  group('a photo', () {
    testWidgets('is sent at once, waited for, and its verdict shown on the same page', (tester) async {
      final app = await openApp(tester);
      app.h.backend.checks(create: (_) => checkReply(checkJson(state: 'analysing'), 202));
      app.h.backend.check([checkReply(checkJson(state: 'analysing')), checkReply(checkJson())]);
      await go(app, AtlasRoutes.check);
      await app.tap(key('buying.camera'));
      expect(app.picker.calls, [PhotoSource.camera]);
      expect(key('check.waiting'), findsOneWidget);
      await tester.pump(CheckController.firstWait);
      await app.settle();
      expect(key('check.verdict.worthIt'), findsOneWidget);
      final lists = sent(app, 'GET', P.checks).length;
      await app.tap(key('check.back'));
      await tester.pump(const Duration(seconds: 1));
      expect(key('buying.start'), findsOneWidget);
      expect(sent(app, 'GET', P.checks).length, lists + 1);
      await end(app);
    });

    testWidgets('"Bekor qilish" while it is analysed deletes the check', (tester) async {
      final app = await openApp(tester);
      app.h.backend.checks(create: (_) => checkReply(checkJson(state: 'analysing'), 202));
      app.h.backend.check([checkReply(checkJson(state: 'analysing'))]);
      await go(app, AtlasRoutes.check);
      await app.tap(key('buying.gallery'));
      await app.tap(key('check.cancel'));
      await tester.pump(const Duration(seconds: 1));
      expect(sent(app, 'DELETE', P.check(checkId)), hasLength(1));
      expect(key('buying.start'), findsOneWidget);
      await end(app);
    });

    testWidgets('without a network stays on the page and is sent again by the button', (tester) async {
      final app = await openApp(tester);
      var posts = 0;
      app.h.backend.checks(
        create: (_) => ++posts == 1
            ? TransportFailure(DioExceptionType.connectionError)
            : checkReply(checkJson(state: 'analysing'), 202),
      );
      app.h.backend.check([checkReply(checkJson())]);
      await go(app, AtlasRoutes.check);
      await app.tap(key('buying.camera'));
      expect(key('buying.failed'), findsOneWidget);
      expect(posts, 1);
      await app.tap(key('buying.resend'));
      expect(posts, 2);
      expect(app.picker.calls, hasLength(1));
      expect(key('check.result'), findsOneWidget);
      await end(app);
    });

    testWidgets('fewer than three clothes: says so and leads to adding', (tester) async {
      final app = await openApp(tester);
      app.h.backend.checks(create: (_) => refusal(409, 'WARDROBE_TOO_SMALL'));
      await go(app, AtlasRoutes.check);
      await app.tap(key('buying.camera'));
      expect(key('buying.refused'), findsOneWidget);
      await app.tap(key('buying.addClothes'));
      expect(find.byType(AddItemScreen), findsOneWidget);
      await end(app);
    });

    testWidgets('Premium only: offers Premium', (tester) async {
      final app = await openApp(tester);
      app.h.backend.script(P.subscription, [JsonReply(200, subscriptionJson(payments: true))]);
      app.h.backend.checks(create: (_) => refusal(403, 'PREMIUM_REQUIRED'));
      await go(app, AtlasRoutes.check);
      await app.tap(key('buying.camera'));
      expect(key('buying.locked'), findsOneWidget);
      expect(find.byType(PremiumOfferButton), findsOneWidget);
      expect(key('buying.camera'), findsNothing);
      await end(app);
    });
  });

  group('no verdict', () {
    testWidgets('not one clear garment: another photo from here, and the check is removed', (tester) async {
      final app = await openCheck(tester, [checkJson(state: 'rejected')]);
      app.h.backend.checks(
        create: (_) => checkReply(checkJson(id: 'chk-9', state: 'analysing'), 202),
      );
      app.h.backend.check([checkReply(checkJson(id: 'chk-9'))], id: 'chk-9');
      expect(find.text('Bitta kiyim aniq ko‘rinmadi'), findsOneWidget);
      expect(sent(app, 'DELETE', P.check(checkId)), isEmpty);
      await app.tap(key('check.back'));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(sent(app, 'DELETE', P.check(checkId)), hasLength(1));
      await end(app);
    });

    testWidgets('"Galereyadan tanlash" there takes the next photo at once', (tester) async {
      final app = await openApp(tester);
      app.h.backend.checks(
        create: (_) => checkReply(checkJson(id: 'chk-9', state: 'analysing'), 202),
        list: checksReply([summaryJson(checkId, state: 'rejected')]),
      );
      app.h.backend.check([checkReply(checkJson(state: 'rejected'))]);
      app.h.backend.check([checkReply(checkJson(id: 'chk-9'))], id: 'chk-9');
      await go(app, AtlasRoutes.check);
      await app.tap(key('buying.recent.$checkId'));
      await app.tap(key('check.again.gallery'));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(app.picker.calls, [PhotoSource.gallery]);
      expect(key('check.verdict.worthIt'), findsOneWidget);
      await end(app);
    });

    testWidgets('failed: "Qayta urinish" analyses it again', (tester) async {
      final app = await openCheck(tester, [checkJson(state: 'failed'), checkJson()]);
      app.h.backend.handlers[P.checkRetry(checkId)] = (_) => checkReply(checkJson(state: 'analysing'), 202);
      expect(find.text('Tahlil qilinmadi'), findsOneWidget);
      await app.tap(key('check.retry'));
      expect(key('check.waiting'), findsOneWidget);
      await tester.pump(CheckController.firstWait);
      await app.settle();
      expect(key('check.result'), findsOneWidget);
      await end(app);
    });

    testWidgets('a retry refused for the day’s limit says so and keeps the page', (tester) async {
      final app = await openCheck(tester, [checkJson(state: 'failed')]);
      app.h.backend.handlers[P.checkRetry(checkId)] = (_) => refusal(429, 'AI_QUOTA_EXCEEDED');
      await app.tap(key('check.retry'));
      expect(noticeIn(tester, 'check.refused'), contains('Bugungi tekshiruvlar tugadi'));
      expect(key('check.failed'), findsOneWidget);
      await end(app);
    });

    testWidgets('a check that is gone says so', (tester) async {
      final app = await openApp(tester);
      app.h.backend.check([refusal(404, 'NOT_FOUND')]);
      await go(app, AtlasRoutes.checkItem(checkId));
      expect(find.text(AppStrings.current.buyingGone), findsOneWidget);
      await app.tap(key('check.back'));
      expect(key('buying.start'), findsOneWidget);
      await end(app);
    });
  });

  group('the verdict', () {
    testWidgets('worth it: the outfits, the occasions and the reasons, in the canvas’ words', (tester) async {
      final app = await openCheck(tester, [checkJson()]);
      for (final t in [
        'Kulrang palto',
        'Ustki kiyim, klassik uslub',
        'Olsa arziydi',
        'Kiyimlaringiz bilan',
        'Bo‘shliqni to‘ldiradi',
        'O‘xshashi yo‘q',
        'Uslubingizga mos',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(key('check.lacks'), findsNothing);
      expect(key('check.compare'), findsNothing);
      await end(app);
    });

    testWidgets('bought: the garment is added and its page opens; then the check leads there', (tester) async {
      var added = false;
      final app = await openApp(tester);
      app.h.backend.handlers[P.check(checkId)] = (_) => checkReply(checkJson(addedItemId: added ? 'new-1' : null));
      app.h.backend.handlers[P.checkAdd(checkId)] = (_) {
        added = true;
        return JsonReply(201, {'item': itemJson('new-1')});
      };
      await go(app, AtlasRoutes.checkItem(checkId));
      await app.tap(key('check.bought'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(ItemDetailScreen), findsOneWidget);
      app.router.pop();
      await app.settle();
      await tester.pump(const Duration(seconds: 1));
      expect(key('check.inWardrobe'), findsOneWidget);
      expect(key('check.bought'), findsNothing);
      expect(key('check.correct'), findsNothing);
      await app.tap(key('check.inWardrobe'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(ItemDetailScreen), findsOneWidget);
      expect(app.h.backend.calls(P.checkAdd(checkId)), 1);
      await end(app);
    });

    testWidgets('bought with a full wardrobe: says so, offers Premium, keeps the check', (tester) async {
      final app = await openCheck(tester, [checkJson()]);
      app.h.backend.handlers[P.checkAdd(checkId)] = (_) => refusal(403, 'WARDROBE_LIMIT_REACHED');
      await app.tap(key('check.bought'));
      expect(key('check.refused'), findsOneWidget);
      expect(find.byType(PremiumOfferButton), findsOneWidget);
      expect(key('check.bought'), findsOneWidget);
      await end(app);
    });

    testWidgets('something missing: leads to adding it, then the result is worked out again', (tester) async {
      final app = await openCheck(tester, [thinkJson(), checkJson()]);
      expect(find.text('Yangi ko‘ylak'), findsOneWidget);
      expect(find.text('Poyabzal yo‘q'), findsOneWidget);
      await app.tap(key('check.addKind'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(AddItemScreen), findsOneWidget);
      app.router.pop();
      await app.settle();
      await tester.pump(const Duration(seconds: 1));
      expect(key('check.verdict.worthIt'), findsOneWidget);
      await end(app);
    });

    testWidgets('not needed: beside the owned one, without outfits; "Boshqasini tekshirish" goes back', (tester) async {
      final app = await openCheck(tester, [skipJson()]);
      expect(find.text('Garderobingizda hozir 3 ta sviter bor.'), findsOneWidget);
      expect(find.text('Do‘konda'), findsOneWidget);
      expect(find.text('Sizda bor'), findsOneWidget);
      expect(key('check.outfits'), findsNothing);
      await app.tap(key('check.another'));
      await tester.pump(const Duration(seconds: 1));
      expect(key('buying.start'), findsOneWidget);
      await end(app);
    });

    testWidgets('"…" deletes after a question', (tester) async {
      final app = await openCheck(tester, [checkJson()]);
      await app.tap(key('check.more'));
      await tester.pump(const Duration(seconds: 1));
      await app.tap(key('check.delete'));
      expect(sent(app, 'DELETE', P.check(checkId)), isEmpty);
      await app.tap(key('check.confirmDelete'));
      await tester.pump(const Duration(seconds: 1));
      expect(sent(app, 'DELETE', P.check(checkId)), hasLength(1));
      expect(key('buying.start'), findsOneWidget);
      await end(app);
    });
  });

  group('the correction', () {
    Future<App> openEdit(
      WidgetTester tester, {
      required FakeReply Function(SentRequest) on,
      Map<String, num> confidences = const {},
    }) async {
      final app = await openCheck(tester, [checkJson(garment: garmentJson(confidences: confidences))], on: on);
      await app.tap(key('check.correct'));
      await tester.pump(const Duration(seconds: 1));
      return app;
    }

    testWidgets('sends what changed; the page shows the new result', (tester) async {
      final app = await openEdit(tester, on: (_) => checkReply(skipJson()));
      await app.tap(key('checkEdit.kind.jacket'));
      await app.tap(key('checkEdit.color.navy'));
      await app.tap(key('checkEdit.save'));
      await tester.pump(const Duration(seconds: 1));
      final patch = sent(app, 'PATCH', P.check(checkId)).single;
      final body = jsonDecode(patch.bodyText) as Map<String, Object?>;
      expect(body['subcategory'], 'jacket');
      expect((body['colors']! as List).first, 'navy');
      expect(body.containsKey('pattern'), isFalse);
      expect(key('checkEdit'), findsNothing);
      expect(key('check.verdict.skip'), findsOneWidget);
      await end(app);
    });

    testWidgets('nothing changed: closes without a request', (tester) async {
      final app = await openEdit(tester, on: (_) => checkReply(skipJson()));
      await app.tap(key('checkEdit.save'));
      await tester.pump(const Duration(seconds: 1));
      expect(key('checkEdit'), findsNothing);
      expect(sent(app, 'PATCH', P.check(checkId)), isEmpty);
      await end(app);
    });

    testWidgets('another kind from the sheet shows that kind’s own list', (tester) async {
      final app = await openEdit(tester, on: (_) => checkReply(skipJson()));
      await app.tap(key('checkEdit.kind.other'));
      await tester.pump(const Duration(seconds: 1));
      await app.tap(key('checkEdit.kinds.knit'));
      await tester.pump(const Duration(seconds: 1));
      expect(key('checkEdit.kind.knit'), findsOneWidget);
      expect(key('checkEdit.kind.coat'), findsNothing);
      await end(app);
    });

    testWidgets('refused: says why and keeps the choices', (tester) async {
      final app = await openEdit(tester, on: (_) => TransportFailure(DioExceptionType.connectionError));
      await app.tap(key('checkEdit.kind.jacket'));
      await app.tap(key('checkEdit.save'));
      expect(key('checkEdit.refused'), findsOneWidget);
      final chip = tester.getSemantics(key('checkEdit.kind.jacket'));
      expect(chip, isSemantics(isSelected: true));
      await end(app);
    });

    testWidgets('what the analysis was not sure of is marked', (tester) async {
      final app = await openEdit(tester, on: (_) => checkReply(skipJson()), confidences: const {'colors': 0.3});
      expect(key('checkEdit.unsure.colors'), findsOneWidget);
      expect(key('checkEdit.unsure.kind'), findsNothing);
      await end(app);
    });
  });
}
