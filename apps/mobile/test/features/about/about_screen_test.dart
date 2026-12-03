import 'package:atlas_mobile/core/links/link_launcher.dart';
import 'package:atlas_mobile/features/about/presentation/about_screen.dart';
import 'package:atlas_mobile/features/legal/presentation/legal_document_screen.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../profile/profile_screens_test.dart' show ProfileApp;

const _support = '/api/v1/app/support';

/// "Ilova haqida va yordam" (the owner's mockup `design/m5-about.jpg`): the
/// contacts come from the server (the owner sets them in the admin panel).
void main() {
  setUpAll(loadAppFonts);

  Map<String, Object?> support({String? email, String? telegram, String? faqUrl}) => {
    'email': email,
    'telegram': telegram,
    'faqUrl': faqUrl,
  };

  Future<(ProfileApp, List<Uri>)> openAbout(
    WidgetTester tester, {
    FakeReply Function()? reply,
    bool launches = true,
  }) async {
    final app = ProfileApp(tester);
    final opened = <Uri>[];
    app.h.backend.handlers[_support] = (_) =>
        (reply ?? () => JsonReply(200, support(email: 'support@lookly.uz', faqUrl: 'https://lookly.uz/#savollar')))();
    await app.start(
      overrides: [
        linkLauncherProvider.overrideWithValue((link) async {
          opened.add(link);
          return launches;
        }),
      ],
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('profile.about')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await app.tap(find.byKey(const Key('profile.about')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    return (app, opened);
  }

  testWidgets('Profile → About: the version, the contacts the server sets, and only those', (tester) async {
    final (app, opened) = await openAbout(tester);
    expect(find.byType(AboutScreen), findsOneWidget);
    expect(find.text('Shaxsiy AI stilist · Versiya 0.1.0'), findsOneWidget);
    expect(find.byKey(const Key('about.email')), findsOneWidget);
    expect(find.byKey(const Key('about.faq')), findsOneWidget);
    expect(find.byKey(const Key('about.telegram')), findsNothing, reason: 'no Telegram address set');
    await app.tap(find.byKey(const Key('about.email')));
    await app.tap(find.byKey(const Key('about.faq')));
    expect(opened, [Uri.parse('mailto:support@lookly.uz'), Uri.parse('https://lookly.uz/#savollar')]);
  });

  testWidgets('a Telegram username set in the admin panel opens t.me', (tester) async {
    final (app, opened) = await openAbout(tester, reply: () => JsonReply(200, support(telegram: 'lookly_support')));
    expect(find.byKey(const Key('about.email')), findsNothing);
    await app.tap(find.byKey(const Key('about.telegram')));
    expect(opened, [Uri.parse('https://t.me/lookly_support')]);
  });

  testWidgets('nothing set: no empty "Yordam" card; the documents stay', (tester) async {
    await openAbout(tester, reply: () => JsonReply(200, support()));
    expect(find.text('Yordam'), findsNothing);
    expect(find.text('Huquqiy'), findsOneWidget);
    expect(find.byKey(const Key('about.terms')), findsOneWidget);
    expect(find.byKey(const Key('about.privacy')), findsOneWidget);
  });

  testWidgets('the contacts fail to load: it says so, and a retry loads them', (tester) async {
    var fail = true;
    final (app, _) = await openAbout(
      tester,
      reply: () => fail ? JsonReply(500, errorBody('INTERNAL')) : JsonReply(200, support(email: 'support@lookly.uz')),
    );
    expect(find.byKey(const Key('about.retry')), findsOneWidget);
    fail = false;
    await app.tap(find.byKey(const Key('about.retry')));
    expect(find.byKey(const Key('about.email')), findsOneWidget);
  });

  testWidgets('nothing can open the link: a message instead of silence', (tester) async {
    final (app, _) = await openAbout(tester, launches: false);
    await app.tap(find.byKey(const Key('about.email')));
    expect(find.text('Havolani ochib bo‘lmadi. Keyinroq urinib ko‘ring.'), findsOneWidget);
  });

  testWidgets('a document opens in the app; back returns to About', (tester) async {
    final (app, _) = await openAbout(tester);
    await app.tap(find.byKey(const Key('about.privacy')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(LegalDocumentScreen), findsOneWidget);
    await app.tap(find.byType(BackButton));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(AboutScreen), findsOneWidget);
  });

  for (final (w, h, top, bottom, scale) in [(390.0, 844.0, 47.0, 34.0, 1.0), (320.0, 568.0, 20.0, 0.0, 1.6)]) {
    testWidgets('$w×$h at text $scale: rows whole and ≥ 48 pt', (tester) async {
      tester.view.physicalSize = Size(w * 3, h * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openAbout(tester);
      expect(tester.takeException(), isNull);
      for (final key in ['about.email', 'about.faq', 'about.terms', 'about.privacy']) {
        final f = find.byKey(Key(key));
        await tester.scrollUntilVisible(f, 120, scrollable: find.byType(Scrollable).first);
        expect(tester.getSize(f).height, greaterThanOrEqualTo(48), reason: key);
        for (final e in find.descendant(of: f, matching: find.byType(RichText)).evaluate()) {
          final p = e.renderObject! as RenderParagraph;
          expect(p.size.width, greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5), reason: key);
        }
      }
      expect(tester.getSize(find.byKey(const Key('about.back'))), const Size(48, 48));
    });
  }
}
