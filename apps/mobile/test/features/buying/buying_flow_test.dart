import 'dart:async';

import 'package:atlas_mobile/core/l10n/l10n.dart';
import 'package:atlas_mobile/core/legal/providers.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/network/user_messages.dart';
import 'package:atlas_mobile/core/subscription/providers.dart';
import 'package:atlas_mobile/features/buying/presentation/buying_parts.dart';
import 'package:atlas_mobile/features/buying/presentation/check_controller.dart';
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
import '../wardrobe/wardrobe_fixtures.dart' show accepted, itemJson, pageJson, photo;
import 'buying_app.dart';
import 'buying_fixtures.dart';

/// What the reviews of BA2.6 found: photos no tap sent, checks nobody asked
/// to keep, pages left while something is under way.
void main() {
  Future<void> second(App app) async {
    await app.tester.pump(const Duration(seconds: 1));
    await app.settle();
  }

  Future<void> lock(App app) async {
    app.h.backend.script(P.subscription, [
      JsonReply(200, subscriptionJson(payments: true, locked: const ['buyingAdvisor'])),
    ]);
    unawaited(app.container.read(subscriptionProvider.notifier).refresh());
    await app.settle();
    await app.settle();
  }

  group('a photo found after Android closed the app', () {
    Future<App> found(WidgetTester tester, {bool on = true, int left = 4, bool locked = false}) async {
      final app = await openApp(tester, on: on);
      if (locked) await lock(app);
      app.h.backend.checks(
        create: (_) => checkReply(checkJson(state: 'analysing'), 202),
        list: checksReply(const [], left: left),
      );
      app.h.backend.check([checkReply(checkJson())]);
      app.picker.lost = photo();
      await go(app, AtlasRoutes.check);
      return app;
    }

    testWidgets('waits: only the button sends it', (tester) async {
      final app = await found(tester);
      expect(key('buying.kept'), findsOneWidget);
      expect(sent(app, 'POST', P.checks), isEmpty);
      await app.tap(key('buying.send'));
      expect(sent(app, 'POST', P.checks), hasLength(1));
      expect(app.picker.calls, isEmpty);
      expect(key('check.result'), findsOneWidget);
      await end(app);
    });

    testWidgets('fits a small phone at large text', (tester) async {
      tester.view
        ..physicalSize = const Size(320, 640)
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final app = await found(tester);
      expect(tester.takeException(), isNull);
      expect(key('buying.send').hitTestable(), findsOneWidget);
      await end(app);
    });

    testWidgets('can be dropped for another one', (tester) async {
      final app = await found(tester);
      await app.tap(key('buying.otherPhoto'));
      expect(key('buying.start'), findsOneWidget);
      expect(sent(app, 'POST', P.checks), isEmpty);
      await end(app);
    });

    testWidgets('asks for the consents first', (tester) async {
      final app = await found(tester);
      app.h.backend.script(P.consents, [JsonReply(200, consentsJson(ai: false, abroad: false))]);
      unawaited(app.container.read(aiConsentsProvider.notifier).refresh());
      await app.settle();
      await app.tap(key('buying.send'));
      expect(key('aiConsent.sheet'), findsOneWidget);
      expect(sent(app, 'POST', P.checks), isEmpty);
      await end(app);
    });

    testWidgets('none left today: the button rests and the line says when', (tester) async {
      final app = await found(tester, left: 0);
      await app.tap(key('buying.send'));
      expect(sent(app, 'POST', P.checks), isEmpty);
      expect(find.descendant(of: key('buying.left'), matching: find.textContaining('Bugungi')), findsOneWidget);
      await end(app);
    });

    testWidgets('switched off: says so, nothing to send with', (tester) async {
      final off = await found(tester, on: false);
      expect(key('buying.off'), findsOneWidget);
      expect(key('buying.send'), findsNothing);
      await end(off);
    });

    testWidgets('Premium only: says so, nothing to send with', (tester) async {
      final app = await found(tester, locked: true);
      expect(key('buying.locked'), findsOneWidget);
      expect(key('buying.send'), findsNothing);
      await end(app);
    });
  });

  testWidgets('sending again after AI_CONSENT_REQUIRED asks for the consents first', (tester) async {
    final app = await openApp(tester);
    var posts = 0;
    app.h.backend.checks(
      create: (_) => ++posts == 1
          ? TransportFailure(DioExceptionType.connectionError)
          : checkReply(checkJson(state: 'analysing'), 202),
    );
    await go(app, AtlasRoutes.check);
    await app.tap(key('buying.camera'));
    // Withdrawn on another phone meanwhile.
    app.h.backend.script(P.consents, [JsonReply(200, consentsJson(ai: false, abroad: false))]);
    unawaited(app.container.read(aiConsentsProvider.notifier).refresh());
    await app.settle();
    await app.tap(key('buying.resend'));
    expect(key('aiConsent.sheet'), findsOneWidget);
    expect(posts, 1);
    await end(app);
  });

  group('a check whose photo was not clear', () {
    testWidgets('is gone from the list once its page closes, also while the server still lists it', (tester) async {
      final app = await openApp(tester);
      app.h.backend.checks(list: checksReply([summaryJson(checkId, state: 'rejected'), summaryJson('chk-2')]));
      final slow = Gate();
      app.h.backend.handlers[P.check(checkId)] = (r) async {
        if (r.method == 'DELETE') await slow.future;
        return r.method == 'DELETE' ? JsonReply(200, {'ok': true}) : checkReply(checkJson(state: 'rejected'));
      };
      await go(app, AtlasRoutes.check);
      await app.tap(key('buying.recent.$checkId'));
      await app.tap(key('check.back'));
      await second(app);
      expect(sent(app, 'DELETE', P.check(checkId)), hasLength(1));
      expect(key('buying.recent.chk-2'), findsOneWidget);
      expect(key('buying.recent.$checkId'), findsNothing);
      slow.open();
      await second(app);
      expect(key('buying.recent.$checkId'), findsNothing);
      await end(app);
    });

    testWidgets('comes back when it could not be deleted', (tester) async {
      final app = await openApp(tester);
      app.h.backend.checks(list: checksReply([summaryJson(checkId, state: 'rejected')]));
      app.h.backend.check([
        checkReply(checkJson(state: 'rejected')),
      ], on: (_) => TransportFailure(DioExceptionType.connectionError));
      await go(app, AtlasRoutes.check);
      await app.tap(key('buying.recent.$checkId'));
      await app.tap(key('check.back'));
      await second(app);
      expect(key('buying.recent.$checkId'), findsOneWidget, reason: 'its photo is still on the server');
      await end(app);
    });

    testWidgets('none left today: no other photo from there', (tester) async {
      final app = await openApp(tester);
      app.h.backend.checks(list: checksReply([summaryJson(checkId, state: 'rejected')], left: 0));
      app.h.backend.check([checkReply(checkJson(state: 'rejected'))]);
      await go(app, AtlasRoutes.check);
      await app.tap(key('buying.recent.$checkId'));
      await app.tap(key('check.again.camera'));
      expect(key('check.notClear'), findsOneWidget);
      expect(find.descendant(of: key('check.left'), matching: find.textContaining('Bugungi')), findsOneWidget);
      await end(app);
    });

    testWidgets('refused by the AI service: the server’s own words', (tester) async {
      final app = await openCheck(tester, [
        checkJson(state: 'rejected', reason: 'image_rejected', message: 'Bu rasmni tekshirib bo‘lmadi.'),
      ]);
      expect(find.text('Bu rasmni tekshirib bo‘lmadi.'), findsOneWidget);
      expect(find.text('Bitta kiyim aniq ko‘rinmadi'), findsNothing);
      await end(app);
    });
  });

  group('"Sotib oldim", the page left before the answer', () {
    Future<(App, Gate)> leave(WidgetTester tester, FakeReply answer) async {
      final app = await openCheck(tester, [checkJson()]);
      app.h.backend.handlers[P.checkAdd(checkId)] = (_) => answer;
      final gate = app.h.backend.gates[P.checkAdd(checkId)] = Gate();
      await app.tap(key('check.bought'));
      await app.tap(key('check.back'));
      await second(app);
      expect(key('buying.start'), findsOneWidget);
      return (app, gate);
    }

    testWidgets('the wardrobe is read again; the item does not open', (tester) async {
      final (app, gate) = await leave(tester, JsonReply(201, {'item': itemJson('new-1')}));
      final reads = app.h.backend.calls(P.wardrobe);
      gate.open();
      await second(app);
      expect(app.h.backend.calls(P.wardrobe), reads + 1);
      expect(find.byType(ItemDetailScreen), findsNothing);
      await end(app);
    });

    testWidgets('a refusal is said on the page the user is on', (tester) async {
      final (app, gate) = await leave(tester, refusal(403, 'WARDROBE_LIMIT_REACHED'));
      gate.open();
      await second(app);
      expect(find.text(UserMessages.wardrobeLimitReached(null)), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await end(app);
    });
  });

  testWidgets('what an outfit lacks is shown only for "O‘ylab ko‘ring"', (tester) async {
    final app = await openCheck(tester, [
      checkJson(result: resultJson(missing: const ['shoes'])),
    ]);
    expect(key('check.verdict.worthIt'), findsOneWidget);
    expect(key('check.lacks'), findsNothing);
    await end(app);
  });

  group('"Poyabzal qo‘shish"', () {
    Future<App> add(WidgetTester tester, FakeReply Function(int read) check) async {
      final app = await openApp(tester);
      var reads = 0;
      app.h.backend.handlers[P.check(checkId)] = (_) => check(++reads);
      app.h.backend.handlers[P.wardrobe] = (r) =>
          r.method == 'POST' ? accepted('new-1') : JsonReply(200, pageJson(['a', 'b']));
      await go(app, AtlasRoutes.check);
      app.router.push(AtlasRoutes.checkItem(checkId)).ignore();
      await second(app);
      await app.tap(key('check.addKind'));
      await second(app);
      await app.tap(key('add.gallery'));
      await app.tap(key('add.upload'));
      await second(app);
      expect(sent(app, 'POST', P.wardrobe), hasLength(1));
      expect(find.byType(AddItemScreen), findsNothing);
      expect(key('check.verdict.think'), findsOneWidget, reason: 'back on the check, the shoes still analysed');
      return app;
    }

    testWidgets('a real add comes back to the check, which changes once the shoes are analysed', (tester) async {
      final app = await add(tester, (read) => checkReply(read < 4 ? thinkJson() : checkJson()));
      await tester.pump(CheckController.firstWait);
      await app.settle();
      await tester.pump(CheckController.firstWait * 2);
      await app.settle();
      expect(key('check.verdict.worthIt'), findsOneWidget);
      // One more read, to see it does not change again.
      await tester.pump(CheckController.lastWait);
      await app.settle();
      final reads = sent(app, 'GET', P.check(checkId)).length;
      await tester.pump(const Duration(minutes: 5));
      await app.settle();
      expect(sent(app, 'GET', P.check(checkId)), hasLength(reads), reason: 'nothing more to wait for');
      await end(app);
    });

    /// Opens the check, then adds two photos from the gallery at once. The
    /// server analyses the uploads in [analysing] until the test removes
    /// them; the check is what the wardrobe gives by then.
    Future<(App, Set<String>)> addTwo(WidgetTester tester, {bool secondRefused = false}) async {
      final app = await openApp(tester);
      final analysing = <String>{};
      var posts = 0;
      app.h.backend.handlers[P.uploads] = (_) => JsonReply(200, {
        'uploads': [for (final id in analysing) acceptedUploadJson(id)],
        'hasMore': false,
      });
      app.h.backend.handlers[P.wardrobe] = (r) {
        if (r.method != 'POST') return JsonReply(200, pageJson(['a', 'b']));
        final id = 'new-${++posts}';
        if (secondRefused && posts == 2) return refusal(422, 'NOT_A_GARMENT');
        analysing.add(id);
        return accepted(id);
      };
      app.h.backend.handlers[P.check(checkId)] = (_) => checkReply(switch (analysing.length) {
        2 => thinkJson(),
        1 when !secondRefused => thinkJson(missing: const ['bottom']),
        1 => thinkJson(),
        _ => posts == 0 ? thinkJson() : checkJson(),
      });
      await go(app, AtlasRoutes.check);
      app.router.push(AtlasRoutes.checkItem(checkId)).ignore();
      await second(app);
      await app.tap(key('check.addKind'));
      await second(app);
      app.picker.gallery = [photo('a.jpg'), photo('b.jpg')];
      await app.tap(key('add.gallery'));
      await second(app);
      return (app, analysing);
    }

    Future<void> minutes(App app, int n) async {
      for (var i = 0; i < n * 2; i++) {
        await app.tester.pump(CheckController.lastWait);
        await app.settle();
      }
    }

    Future<void> readsEnd(App app) async {
      final reads = sent(app, 'GET', P.check(checkId)).length;
      await minutes(app, 5);
      expect(sent(app, 'GET', P.check(checkId)), hasLength(reads), reason: 'nothing more to wait for');
    }

    testWidgets('two clothes at once: read until both are analysed, however long the second takes', (tester) async {
      final (app, analysing) = await addTwo(tester);
      expect(find.byType(AddItemScreen), findsNothing);
      analysing.remove('new-1');
      await minutes(app, 8);
      expect(key('check.verdict.think'), findsOneWidget);
      analysing.clear();
      await minutes(app, 2);
      expect(key('check.verdict.worthIt'), findsOneWidget);
      await readsEnd(app);
      await end(app);
    });

    for (final header in [true, false]) {
      testWidgets('one of two added, then left by the ${header ? 'page’s back' : 'phone’s back'}: counts as added', (
        tester,
      ) async {
        final (app, analysing) = await addTwo(tester, secondRefused: true);
        expect(key('batch.summary'), findsOneWidget);
        if (header) {
          await app.tap(key('add.back'));
        } else {
          await tester.binding.handlePopRoute();
          await app.settle();
        }
        await second(app);
        expect(find.byType(AddItemScreen), findsNothing);
        await minutes(app, 1);
        expect(key('check.verdict.think'), findsOneWidget);
        analysing.clear();
        await minutes(app, 2);
        expect(key('check.verdict.worthIt'), findsOneWidget);
        await readsEnd(app);
        await end(app);
      });
    }

    testWidgets('the waiting has an end', (tester) async {
      final app = await add(tester, (_) => checkReply(thinkJson()));
      for (var i = 0; i < 30; i++) {
        await tester.pump(CheckController.lastWait);
        await app.settle();
      }
      expect(sent(app, 'GET', P.check(checkId)).length, lessThanOrEqualTo(2 + CheckController.readsAfterAdding));
      await end(app);
    });
  });

  group('the user’s style', () {
    Future<void> line(WidgetTester tester, String? matched, String expected) async {
      final app = await openCheck(tester, [checkJson(result: resultJson(matchedStyle: matched))]);
      expect(find.text(expected), findsOneWidget);
      await end(app);
    }

    testWidgets('the garment’s own: named', (t) => line(t, 'classic', 'Siz ko‘proq klassik kiyimlarni tanlaysiz.'));
    testWidgets(
      'one of its family: not claimed to be the garment’s',
      (t) => line(t, 'preppy', 'Bu kiyim siz yoqtiradigan uslubga yaqin.'),
    );
    testWidgets('not said by an older server', (t) => line(t, null, 'Bu kiyim siz yoqtiradigan uslubga yaqin.'));
  });

  testWidgets('Premium only for the user: the entry points carry the mark; otherwise none', (tester) async {
    final app = await openApp(tester);
    await go(app, AtlasRoutes.home);
    expect(find.byKey(const Key('home.buying.premium'), skipOffstage: false), findsNothing);
    await lock(app);
    expect(find.byKey(const Key('home.buying.premium'), skipOffstage: false), findsOneWidget);
    await app.tap(key('shell.addItem'));
    expect(key('addSheet.check.premium'), findsOneWidget);
    expect(key('addSheet.own.premium'), findsNothing);
    await end(app);
  });

  testWidgets('a photo on the phone is decoded at the size it is shown', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Center(child: SizedBox(width: 60, height: 40, child: LocalPhoto(fixtureBytes('plain_landscape.jpg')))),
      ),
    );
    final image = tester.widget<Image>(find.byType(Image)).image;
    expect(image, isA<ResizeImage>());
    final r = image as ResizeImage;
    final ratio = tester.view.devicePixelRatio;
    expect((r.width, r.height, r.policy), ((60 * ratio).ceil(), (40 * ratio).ceil(), ResizeImagePolicy.fit));
  });

  testWidgets('the correction’s chips and its link are 48 high to touch, 44 to see', (tester) async {
    final app = await openCheck(tester, [checkJson()]);
    expect(tester.getSize(key('check.correct')).height, 48);
    expect(tester.getSemantics(key('check.correct')).rect.height, 48);
    await app.tap(key('check.correct'));
    await second(app);
    for (final k in ['checkEdit.kind.coat', 'checkEdit.color.gray', 'checkEdit.pattern.solid']) {
      await tester.ensureVisible(key(k));
      await tester.pump();
      expect(tester.getSize(key(k)).height, 48, reason: k);
      expect(tester.getSemantics(key(k)).rect.height, 48, reason: k);
      expect(
        tester.getSize(find.descendant(of: key(k), matching: find.byType(Material))).height,
        44,
        reason: k,
      );
    }
    // The very edge of the touch area works.
    await tester.ensureVisible(key('checkEdit.kind.jacket'));
    await tester.pump();
    await tester.tapAt(tester.getRect(key('checkEdit.kind.jacket')).topCenter + const Offset(0, 1));
    await app.settle();
    expect(tester.getSemantics(key('checkEdit.kind.jacket')), isSemantics(isSelected: true));
    await end(app);
  });

  testWidgets('a picture of the list whose address ran out: the list is read for a new one', (tester) async {
    final app = await openApp(tester);
    final row = summaryJson('chk-2', image: 'late1');
    final expired = {
      ...row,
      'image': {...checkImage('late1'), 'urlExpiresAt': '2020-01-01T00:00:00.000Z'},
    };
    app.h.backend.script(P.checks, [
      checksReply([expired]),
      checksReply([row]),
    ]);
    app.h.backend.handlers['/api/v1/media/users/u1/late1_thumb.webp'] = (_) =>
        BytesReply(200, fixtureBytes('plain_landscape.jpg'));
    await go(app, AtlasRoutes.check);
    await second(app);
    expect(sent(app, 'GET', P.checks), hasLength(2));
    await end(app);
  });

  group('refused', () {
    for (final (status, code, words) in [
      (429, 'RATE_LIMITED', 'Oldingi tekshiruvlaringiz hali tahlil qilinmoqda.'),
      (503, 'AI_UNAVAILABLE', null),
      (500, 'INTERNAL', null),
      (403, 'AI_CONSENT_REQUIRED', null),
    ]) {
      testWidgets('$code: the photo is kept and can be sent again', (tester) async {
        final app = await openApp(tester);
        app.h.backend.checks(create: (_) => refusal(status, code));
        await go(app, AtlasRoutes.check);
        await app.tap(key('buying.camera'));
        expect(key('buying.failed'), findsOneWidget);
        expect(key('buying.resend'), findsOneWidget);
        if (words != null) expect(find.textContaining(words), findsOneWidget);
        await end(app);
      });
    }

    for (final (status, code) in [
      (413, 'PAYLOAD_TOO_LARGE'),
      (415, 'UNSUPPORTED_IMAGE_FORMAT'),
      (422, 'IMAGE_DIMENSIONS'),
      (422, 'INVALID_IMAGE'),
      (409, 'IDEMPOTENCY_KEY_MISMATCH'),
      (404, 'NOT_FOUND'),
    ]) {
      testWidgets('$code: another photo is asked for', (tester) async {
        final app = await openApp(tester);
        app.h.backend.checks(create: (_) => refusal(status, code));
        await go(app, AtlasRoutes.check);
        await app.tap(key('buying.camera'));
        expect(key('buying.refused'), findsOneWidget);
        expect(key('buying.camera'), findsOneWidget);
        await end(app);
      });
    }

    testWidgets('WARDROBE_TOO_SMALL on "Qayta urinish": leads to adding and back', (tester) async {
      final app = await openCheck(tester, [checkJson(state: 'failed')]);
      app.h.backend.handlers[P.checkRetry(checkId)] = (_) => refusal(409, 'WARDROBE_TOO_SMALL');
      await app.tap(key('check.retry'));
      await app.tap(key('check.addClothes'));
      await second(app);
      expect(find.byType(AddItemScreen), findsOneWidget);
      await end(app);
    });

    testWidgets('FEATURE_DISABLED and PREMIUM_REQUIRED on "Qayta urinish": said there', (tester) async {
      final app = await openCheck(tester, [checkJson(state: 'failed')]);
      app.h.backend.script(P.subscription, [JsonReply(200, subscriptionJson(payments: true))]);
      app.h.backend.script(P.checkRetry(checkId), [refusal(403, 'PREMIUM_REQUIRED'), refusal(503, 'FEATURE_DISABLED')]);
      await app.tap(key('check.retry'));
      expect(key('premium.offer'), findsOneWidget);
      await app.tap(key('check.retry'));
      expect(key('check.refused'), findsOneWidget);
      expect(key('premium.offer'), findsNothing);
      await end(app);
    });
  });
}
