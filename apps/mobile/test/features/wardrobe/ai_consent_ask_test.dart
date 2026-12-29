import 'dart:async';

import 'package:atlas_mobile/core/legal/ai_consents.dart';
import 'package:atlas_mobile/core/legal/legal_repository.dart';
import 'package:atlas_mobile/core/legal/providers.dart';
import 'package:atlas_mobile/core/network/providers.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/add_item_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'app_harness.dart';

/// The consents are read only once [gate] opens (a slow network).
class _SlowConsents extends LegalRepository {
  _SlowConsents(super.client, this.gate);
  final Future<void> gate;

  @override
  Future<AiConsents> consents() async {
    await gate;
    return super.consents();
  }
}

/// A photo goes to the AI service only with both AI consents: they are asked
/// for before the photo is taken, and again when the server says one is gone.
void main() {
  setUpAll(loadAppFonts);

  Finder key(String k) => find.byKey(Key(k));
  final sheet = key('aiConsent.sheet');
  Future<void> tick(App app, String name) =>
      app.tap(find.descendant(of: key('aiConsent.$name'), matching: find.byType(Checkbox)));

  Future<App> openAdd(WidgetTester tester, Map<String, Object?> consents) async {
    final app = App(tester);
    app.h.backend.script(P.consents, [JsonReply(200, consents)]);
    await app.start();
    app.router.go('/wardrobe/add');
    await app.settle();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(AddItemScreen), findsOneWidget);
    return app;
  }

  testWidgets('both given: straight to the photo', (tester) async {
    final app = await openAdd(tester, consentsJson());
    await app.tap(key('add.gallery'));
    expect(sheet, findsNothing);
    expect(key('add.upload'), findsOneWidget);
  });

  testWidgets('none given: asked first; every box is needed; then the photo opens', (tester) async {
    final app = await openAdd(tester, consentsJson(ai: false, abroad: false));
    app.h.backend.script(P.consent('ai_processing'), [JsonReply(200, consentsJson(abroad: false))]);
    app.h.backend.script(P.consent('cross_border'), [JsonReply(200, consentsJson())]);
    await app.tap(key('add.gallery'));
    expect(sheet, findsOneWidget);
    expect(key('add.upload'), findsNothing, reason: 'no photo is taken before the consent');

    await tick(app, 'aiProcessing');
    await app.tap(key('aiConsent.agree'));
    expect(find.text('Davom etish uchun belgilang.'), findsOneWidget);
    expect(app.h.backend.calls(P.consent('ai_processing')), 0);

    await tick(app, 'crossBorder');
    await app.tap(key('aiConsent.agree'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(sheet, findsNothing);
    expect(app.h.backend.calls(P.consent('ai_processing')), 1);
    expect(app.h.backend.calls(P.consent('cross_border')), 1);
    expect(key('add.upload'), findsOneWidget);
  });

  group('a source tapped while the consents are still being read', () {
    Future<(App, Completer<void>)> openSlow(WidgetTester tester) async {
      final app = App(tester);
      final gate = Completer<void>();
      app.h.backend.script(P.consents, [JsonReply(200, consentsJson(ai: false, abroad: false))]);
      await app.start(
        overrides: [
          legalRepositoryProvider.overrideWith((ref) => _SlowConsents(ref.watch(atlasApiClientProvider), gate.future)),
        ],
      );
      app.router.go('/wardrobe/add');
      await app.settle();
      await tester.pump(const Duration(seconds: 1));
      await app.tap(key('add.gallery'));
      expect(sheet, findsNothing);
      expect(key('add.upload'), findsNothing, reason: 'no photo before it is known whether to ask');
      return (app, gate);
    }

    testWidgets('it waits for the answer, then asks', (tester) async {
      final (app, gate) = await openSlow(tester);
      gate.complete();
      await app.settle();
      expect(sheet, findsOneWidget);
      expect(key('add.upload'), findsNothing);
    });

    testWidgets('tapped again meanwhile: one sheet, and nothing is asked again under it', (tester) async {
      final (app, gate) = await openSlow(tester);
      await app.tap(key('add.gallery'));
      await app.tap(key('add.camera'));
      gate.complete();
      await app.settle();
      expect(sheet, findsOneWidget);
      await app.tap(key('aiConsent.notNow'));
      expect(sheet, findsNothing);
      expect(key('add.upload'), findsNothing);
      await app.tap(key('add.gallery'));
      expect(sheet, findsOneWidget, reason: 'a later tap asks as ever');
    });

    testWidgets('not for long: then the photo opens and the server decides', (tester) async {
      final (app, _) = await openSlow(tester);
      await tester.pump(const Duration(seconds: 3));
      await app.settle();
      expect(sheet, findsNothing);
      expect(key('add.upload'), findsOneWidget);
    });
  });

  testWidgets('the first read failed (no signal): a tap reads again, then asks', (tester) async {
    final app = App(tester);
    app.h.backend.script(P.consents, [
      JsonReply(500, errorBody('INTERNAL')),
      JsonReply(200, consentsJson(ai: false, abroad: false)),
    ]);
    await app.start();
    app.router.go('/wardrobe/add');
    await app.settle();
    await tester.pump(const Duration(seconds: 1));
    expect(app.h.backend.calls(P.consents), 1);
    await app.tap(key('add.gallery'));
    await app.settle();
    expect(sheet, findsOneWidget);
    expect(key('add.upload'), findsNothing);
  });

  testWidgets('one given already: only the other is asked; "Hozir emas" takes no photo and gives nothing', (
    tester,
  ) async {
    final app = await openAdd(tester, consentsJson(abroad: false));
    await app.tap(key('add.camera'));
    expect(key('aiConsent.aiProcessing'), findsNothing);
    expect(key('aiConsent.crossBorder'), findsOneWidget);
    await app.tap(key('aiConsent.notNow'));
    await tester.pump(const Duration(seconds: 1));
    expect(sheet, findsNothing);
    expect(key('add.upload'), findsNothing);
    expect(app.h.backend.calls(P.consent('cross_border')), 0);
  });

  testWidgets('giving fails: the sheet says why and stays', (tester) async {
    final app = await openAdd(tester, consentsJson(abroad: false));
    app.h.backend.script(P.consent('cross_border'), [JsonReply(429, errorBody('RATE_LIMITED'))]);
    await app.tap(key('add.gallery'));
    await tick(app, 'crossBorder');
    await app.tap(key('aiConsent.agree'));
    expect(key('aiConsent.error'), findsOneWidget);
    expect(sheet, findsOneWidget);
    expect(key('add.upload'), findsNothing);
  });

  testWidgets('the texts changed after they were loaded: the box is ticked again for the new ones', (tester) async {
    final app = await openAdd(tester, consentsJson(abroad: false));
    app.h.backend.script(P.consent('cross_border'), [
      JsonReply(
        400,
        errorBody(
          'VALIDATION_ERROR',
          details: [
            {'path': 'acceptedLegalVersion', 'message': 'Hujjatlar yangilandi.'},
          ],
        ),
      ),
      JsonReply(200, consentsJson()),
    ]);
    await app.tap(key('add.gallery'));
    await tick(app, 'crossBorder');
    await app.tap(key('aiConsent.agree'));
    expect(key('aiConsent.error'), findsOneWidget);
    await app.tap(key('aiConsent.agree'));
    expect(app.h.backend.calls(P.consent('cross_border')), 1, reason: 'the old tick does not cover the new texts');
    await tick(app, 'crossBorder');
    await app.tap(key('aiConsent.agree'));
    expect(app.h.backend.calls(P.consent('cross_border')), 2);
  });

  testWidgets('the sheet at 320×568 and text 2.0: every action reachable and ≥ 48 pt, a missed box shown', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320 * 3, 568 * 3);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final app = await openAdd(tester, consentsJson(ai: false, abroad: false));
    await app.tap(key('add.gallery'));
    expect(tester.takeException(), isNull);
    for (final name in ['aiProcessing', 'crossBorder', 'privacy', 'agree', 'notNow']) {
      final f = key('aiConsent.$name');
      await tester.ensureVisible(f);
      await tester.pump();
      expect(tester.getRect(f).height, greaterThanOrEqualTo(48), reason: name);
      expect(tester.getRect(f).bottom, lessThanOrEqualTo(568), reason: '$name ${tester.getRect(f)}');
    }
    await app.tap(key('aiConsent.agree'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Davom etish uchun belgilang.'), findsNWidgets(2));
    expect(tester.getRect(key('aiConsent.aiProcessing')).top, inInclusiveRange(0, 568 - 48));
  });

  testWidgets('withdrawn on another device: the server refuses, the photo is kept, "Qayta urinish" asks first', (
    tester,
  ) async {
    final app = App(tester);
    app.h.backend.script(P.consents, [JsonReply(200, consentsJson()), JsonReply(200, consentsJson(ai: false))]);
    var refuse = true;
    var posts = 0;
    await app.start();
    final list = app.h.backend.handlers[P.wardrobe]!;
    app.h.backend.handlers[P.wardrobe] = (r) {
      if (r.method != 'POST') return list(r);
      posts++;
      if (refuse) return JsonReply(403, errorBody('AI_CONSENT_REQUIRED'));
      return JsonReply(202, {'upload': acceptedUploadJson('new-1')});
    };
    app.router.go('/wardrobe/add');
    await app.settle();
    await tester.pump(const Duration(seconds: 1));
    await app.tap(key('add.gallery'));
    await app.tap(key('add.upload'));
    expect(find.textContaining('Profil → Roziliklar'), findsOneWidget);
    expect(posts, 1);

    refuse = false;
    app.h.backend.script(P.consent('ai_processing'), [JsonReply(200, consentsJson())]);
    await app.tap(key('add.retry'));
    expect(sheet, findsOneWidget);
    expect(posts, 1, reason: 'nothing is sent while a consent is known to be missing');
    await tick(app, 'aiProcessing');
    await app.tap(key('aiConsent.agree'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(posts, 2);
    await app.analysed();
  });

  testWidgets('a photo that failed: "Qayta urinish" on its tile asks for the missing consent first', (tester) async {
    final app = App(tester);
    app.h.backend.script(P.consents, [JsonReply(200, consentsJson(abroad: false))]);
    app.h.backend.script(P.uploads, [
      JsonReply(200, {
        'uploads': [acceptedUploadJson('new-1', state: 'failed', reason: 'ai_unavailable')],
        'hasMore': false,
      }),
    ]);
    await app.start();
    await app.tap(key('wardrobe.upload.retry.new-1'));
    expect(sheet, findsOneWidget);
    await app.tap(key('aiConsent.notNow'));
    expect(app.h.backend.calls(P.retryUpload('new-1')), 0);
  });
}
