import 'dart:convert';

import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/state_views.dart';
import 'package:atlas_mobile/features/legal/presentation/consents_screen.dart';
import 'package:atlas_mobile/features/legal/presentation/legal_document_screen.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'legal_test.dart' show LegalApp;

/// Profile → "Roziliklar": each AI consent given and withdrawn on its own.
void main() {
  setUpAll(loadAppFonts);

  Finder key(String k) => find.byKey(Key(k));
  bool on(WidgetTester tester, String name) => tester.widget<Switch>(key('consents.$name')).value;
  String? status(WidgetTester tester, String name) => tester.widget<Text>(key('consents.$name.status')).data;

  Future<LegalApp> open(WidgetTester tester, List<FakeReply> replies) async {
    final app = LegalApp(tester, stored: livePair(1));
    app.h.backend.script(P.consents, replies);
    await app.start(AtlasRoutes.profileConsents);
    return app;
  }

  testWidgets('Profile leads to the page; each consent shows its state and date', (tester) async {
    final app = LegalApp(tester, stored: livePair(1));
    app.h.backend.script(P.consents, [
      JsonReply(200, consentsJson(abroad: false, withdrawnAt: '2026-12-20T07:00:00.000Z')),
    ]);
    await app.start(AtlasRoutes.profile);
    await app.reveal(key('profile.consents'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ConsentsScreen), findsOneWidget);
    expect((on(tester, 'aiProcessing'), on(tester, 'crossBorder')), (true, false));
    expect(status(tester, 'aiProcessing'), '2026-yil 1-dekabr berilgan');
    expect(status(tester, 'crossBorder'), '2026-yil 20-dekabr qaytarib olingan');
  });

  testWidgets('withdrawn on another device since it was read: opening the page shows it', (tester) async {
    final app = await open(tester, [
      JsonReply(200, consentsJson()),
      JsonReply(200, consentsJson(ai: false, withdrawnAt: '2026-12-28T07:00:00.000Z')),
    ]);
    expect(app.h.backend.calls(P.consents), 1);
    expect(on(tester, 'aiProcessing'), isTrue);
    app.router.go(AtlasRoutes.profile);
    await app.settle();
    app.router.go(AtlasRoutes.profileConsents);
    await app.settle();
    expect(app.h.backend.calls(P.consents), 2);
    expect(on(tester, 'aiProcessing'), isFalse);
  });

  testWidgets('withdrawing asks first; "Bekor qilish" sends nothing', (tester) async {
    final app = await open(tester, [JsonReply(200, consentsJson())]);
    app.h.backend.script(P.consent('ai_processing'), [
      JsonReply(200, consentsJson(ai: false, withdrawnAt: '2026-12-28T07:00:00.000Z')),
    ]);
    await app.tap(key('consents.aiProcessing'));
    expect(find.text('Rozilikni qaytarib olasizmi?'), findsOneWidget);
    await app.tap(find.text('Bekor qilish'));
    expect(app.h.backend.calls(P.consent('ai_processing')), 0);
    expect(on(tester, 'aiProcessing'), isTrue);

    await app.tap(key('consents.aiProcessing'));
    await app.tap(key('consents.withdraw'));
    expect(app.h.backend.calls(P.consent('ai_processing')), 1);
    expect((on(tester, 'aiProcessing'), on(tester, 'crossBorder')), (false, true));
  });

  testWidgets('giving needs no question; a refusal is told and the switch stays off', (tester) async {
    final app = await open(tester, [JsonReply(200, consentsJson(ai: false))]);
    expect(status(tester, 'aiProcessing'), 'Berilmagan');
    app.h.backend.script(P.consent('ai_processing'), [
      JsonReply(500, errorBody('INTERNAL')),
      JsonReply(200, consentsJson()),
    ]);
    await app.tap(key('consents.aiProcessing'));
    expect(find.byType(SnackBar), findsOneWidget);
    expect(on(tester, 'aiProcessing'), isFalse);
    await app.tap(key('consents.aiProcessing'));
    expect(on(tester, 'aiProcessing'), isTrue);
    expect(
      (jsonDecode(app.h.backend.to(P.consent('ai_processing')).last.bodyText) as Map<String, Object?>)['granted'],
      isTrue,
    );
  });

  testWidgets('not loaded: an error with a retry; the privacy policy opens from here', (tester) async {
    final app = await open(tester, [JsonReply(500, errorBody('INTERNAL')), JsonReply(200, consentsJson())]);
    expect(find.byType(ErrorStateView), findsOneWidget);
    await app.tap(find.text('Qayta urinish'));
    expect(key('consents.aiProcessing'), findsOneWidget);
    await app.tap(key('consents.privacy'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LegalDocumentScreen), findsOneWidget);
  });

  testWidgets('with a screen reader: the switch is read with the words agreed to', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, [JsonReply(200, consentsJson())]);
    expect(tester.getSemantics(key('consents.aiProcessing')), isSemantics(hasToggledState: true, isToggled: true));
    expect(tester.getSemantics(key('consents.aiProcessing')).label, contains('sun’iy intellekt xizmatida'));
    semantics.dispose();
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('320×568 at text $scale: nothing cut or split', (tester) async {
      tester.view.physicalSize = const Size(320 * 3, 568 * 3);
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, [JsonReply(200, consentsJson())]);
      expect(tester.takeException(), isNull);
      for (final e in find.byType(RichText).evaluate()) {
        final p = e.renderObject! as RenderParagraph;
        expect(p.didExceedMaxLines, isFalse, reason: p.text.toPlainText());
        expect(
          p.size.width,
          greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
          reason: p.text.toPlainText(),
        );
      }
    });
  }
}
