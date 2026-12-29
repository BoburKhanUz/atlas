import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'stylist_screens_test.dart' show StylistApp;

/// A message goes to the AI service only with both AI consents.
void main() {
  Finder key(String k) => find.byKey(Key(k));
  final sheet = key('aiConsent.sheet');
  String typed(WidgetTester tester) => tester
      .widget<EditableText>(find.descendant(of: key('chat.input'), matching: find.byType(EditableText)))
      .controller
      .text;

  Future<void> agree(StylistApp app, String name) async {
    await app.tap(find.descendant(of: key('aiConsent.$name'), matching: find.byType(Checkbox)));
    await app.tap(key('aiConsent.agree'));
    await app.tester.pump(const Duration(seconds: 1));
    await app.settle();
  }

  testWidgets('a consent is missing: asked first; refused, the text stays unsent; given, it goes', (tester) async {
    final app = StylistApp(tester);
    app.h.backend.script(P.consents, [JsonReply(200, consentsJson(ai: false))]);
    await app.start(at: AtlasRoutes.stylistChat('c1'));
    await tester.enterText(key('chat.input'), 'Nima kiyay?');
    await app.settle();
    await app.tap(key('chat.send'));
    expect(sheet, findsOneWidget);
    await app.tap(key('aiConsent.notNow'));
    await tester.pump(const Duration(seconds: 1));
    expect(app.h.backend.calls(P.chat), 0);
    expect(typed(tester), 'Nima kiyay?');

    app.h.backend.script(P.consent('ai_processing'), [JsonReply(200, consentsJson())]);
    await app.tap(key('chat.send'));
    await agree(app, 'aiProcessing');
    expect(app.h.backend.calls(P.chat), 1);
    expect(find.text('Nima kiyay?'), findsOneWidget);
  });

  testWidgets('withdrawn elsewhere: the server refuses, the reason is shown, the text is kept', (tester) async {
    final app = StylistApp(tester);
    app.h.backend.script(P.consents, [JsonReply(200, consentsJson()), JsonReply(200, consentsJson(abroad: false))]);
    app.chatReplies.add(JsonReply(403, errorBody('AI_CONSENT_REQUIRED')));
    await app.start(at: AtlasRoutes.stylistChat('c1'));
    await tester.enterText(key('chat.input'), 'Nima kiyay?');
    await app.settle();
    await app.tap(key('chat.send'));
    expect(find.textContaining('Profil → Roziliklar'), findsOneWidget);
    expect(typed(tester), 'Nima kiyay?');
    expect(app.h.backend.calls(P.chat), 1);

    app.h.backend.script(P.consent('cross_border'), [JsonReply(200, consentsJson())]);
    await app.tap(key('chat.send'));
    expect(sheet, findsOneWidget);
    await agree(app, 'crossBorder');
    expect(app.h.backend.calls(P.chat), 2);
  });
}
