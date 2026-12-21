import 'dart:async';

import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/links/link_launcher.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/faded_edges.dart';
import 'package:atlas_mobile/core/widgets/lookly_card.dart';
import 'package:atlas_mobile/core/widgets/lookly_mark.dart';
import 'package:atlas_mobile/core/widgets/lookly_settings_row.dart';
import 'package:atlas_mobile/core/widgets/lookly_top_bar.dart';
import 'package:atlas_mobile/core/widgets/skeleton.dart';
import 'package:atlas_mobile/features/about/presentation/about_screen.dart';
import 'package:atlas_mobile/features/legal/presentation/legal_document_screen.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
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
    FutureOr<FakeReply> Function()? reply,
    bool launches = true,
    bool throws = false,
  }) async {
    final app = ProfileApp(tester);
    final opened = <Uri>[];
    app.h.backend.handlers[_support] = (_) =>
        (reply ?? () => JsonReply(200, support(email: 'support@lookly.uz', faqUrl: 'https://lookly.uz/#savollar')))();
    await app.start(
      overrides: [
        linkLauncherProvider.overrideWithValue((link) async {
          opened.add(link);
          if (throws) throw PlatformException(code: 'ACTIVITY_NOT_FOUND');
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
    expect(find.text('Shaxsiy AI stilist ·\u00A0Versiya\u00A00.1.0'), findsOneWidget);
    expect(find.byKey(const Key('about.email')), findsOneWidget);
    expect(find.byKey(const Key('about.faq')), findsOneWidget);
    expect(find.byKey(const Key('about.telegram')), findsNothing, reason: 'no Telegram address set');
    await app.tap(find.byKey(const Key('about.email')));
    await app.tap(find.byKey(const Key('about.faq')));
    expect(opened, [Uri.parse('mailto:support@lookly.uz'), Uri.parse('https://lookly.uz/#savollar')]);
  });

  testWidgets('the name under the mark keeps the approved About look (not the sign-in\'s heavier one)', (tester) async {
    await openAbout(tester);
    final names = find.descendant(of: find.byType(LooklyMark), matching: find.text('Lookly'));
    expect(names, findsOneWidget, reason: 'one plain name, no outline drawn under it');
    final style = tester.widget<Text>(names).style!;
    expect(style.fontSize, 44, reason: '0.55 of the 80 pt mark');
    expect(style.letterSpacing, -1.6);
    expect(style.foreground, isNull);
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

  testWidgets('while the contacts load: a card-shaped placeholder, announced once', (tester) async {
    final pending = Completer<FakeReply>();
    final semantics = tester.ensureSemantics();
    final (app, _) = await openAbout(tester, reply: () => pending.future);
    final loading = find.byKey(const Key('about.loading'));
    expect(loading, findsOneWidget);
    expect(find.descendant(of: loading, matching: find.byType(Skeleton)), findsWidgets);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(tester.getSemantics(loading), isSemantics(label: 'Yuklanmoqda', isLiveRegion: true));
    pending.complete(JsonReply(200, support(email: 'support@lookly.uz')));
    await app.settle();
    expect(loading, findsNothing);
    expect(find.byKey(const Key('about.email')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a retry shows that it is working and cannot be tapped twice', (tester) async {
    var calls = 0;
    final pending = Completer<FakeReply>();
    final (app, _) = await openAbout(
      tester,
      reply: () => ++calls == 1 ? JsonReply(500, errorBody('INTERNAL')) : pending.future,
    );
    await app.tap(find.byKey(const Key('about.retry')));
    final row = tester.widget<LooklySettingsRow>(find.byKey(const Key('about.retry')));
    expect((row.loading, row.onTap), (true, null));
    await tester.tap(find.byKey(const Key('about.retry')), warnIfMissed: false);
    await app.settle();
    expect(calls, 2, reason: 'one load at a time');
    pending.complete(JsonReply(200, support(email: 'support@lookly.uz')));
    await app.settle();
    expect(find.byKey(const Key('about.email')), findsOneWidget);
  });

  testWidgets('opened on its own (no page below), back goes to Profile', (tester) async {
    final app = ProfileApp(tester);
    app.h.backend.handlers[_support] = (_) => JsonReply(200, support(email: 'support@lookly.uz'));
    await app.start(at: AtlasRoutes.profileAbout);
    expect(find.byType(AboutScreen), findsOneWidget);
    await app.tap(find.byKey(const Key('about.back')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(AboutScreen), findsNothing);
    expect(app.container.read(routerProvider).routerDelegate.currentConfiguration.uri.path, AtlasRoutes.profile);
  });

  for (final (w, h, top, bottom, scale) in [(390.0, 844.0, 47.0, 34.0, 1.0), (360.0, 740.0, 24.0, 16.0, 1.6)]) {
    testWidgets('$w×$h at text $scale: the header is the other pushed pages\' one — round back button, '
        'title centred and whole, no capsule', (tester) async {
      tester.view.physicalSize = Size(w * 3, h * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openAbout(tester);
      final bar = find.byType(LooklyTopBar);
      expect(bar, findsOneWidget);
      expect(find.descendant(of: bar, matching: find.byKey(const Key('about.back'))), findsOneWidget);
      expect(find.descendant(of: bar, matching: find.text('Ilova haqida')), findsOneWidget);
      expect(find.ancestor(of: find.byKey(const Key('about.back')), matching: find.byType(LooklyCard)), findsNothing);
      final title = tester.getRect(find.text('Ilova haqida'));
      expect(title.center.dx, moreOrLessEquals(w / 2, epsilon: 0.5), reason: 'centred on the screen');
      expect(title.left, greaterThanOrEqualTo(tester.getRect(find.byKey(const Key('about.back'))).right));
      expect(tester.renderObject<RenderParagraph>(find.text('Ilova haqida')).didExceedMaxLines, isFalse);
    });
  }

  testWidgets('the page fades out under the header instead of covering its shadow', (tester) async {
    await openAbout(tester);
    expect(
      find.ancestor(of: find.byKey(const Key('about.version')), matching: find.byType(FadedEdges)),
      findsOneWidget,
    );
  });

  testWidgets('the documents in the mockup\'s order: terms, then privacy', (tester) async {
    await openAbout(tester);
    expect(
      tester.getTopLeft(find.byKey(const Key('about.terms'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const Key('about.privacy'))).dy),
    );
  });

  testWidgets('nothing can open the link: a message instead of silence', (tester) async {
    final (app, _) = await openAbout(tester, launches: false);
    await app.tap(find.byKey(const Key('about.email')));
    expect(find.text('Havolani ochib bo‘lmadi. Keyinroq urinib ko‘ring.'), findsOneWidget);
  });

  testWidgets('the phone fails to open the link: the same message, nothing thrown', (tester) async {
    final (app, _) = await openAbout(tester, throws: true);
    await app.tap(find.byKey(const Key('about.email')));
    expect(tester.takeException(), isNull);
    expect(find.text('Havolani ochib bo‘lmadi. Keyinroq urinib ko‘ring.'), findsOneWidget);
  });

  testWidgets('a document opens in the app; back returns to About', (tester) async {
    final (app, _) = await openAbout(tester);
    await app.tap(find.byKey(const Key('about.privacy')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(LegalDocumentScreen), findsOneWidget);
    await app.tap(find.byKey(const Key('legal.back')));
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
      // "Versiya 0.1.0" keeps its dot: no "·" left alone at a line's end.
      final version = find.byKey(const Key('about.version'));
      await tester.scrollUntilVisible(version, -120, scrollable: find.byType(Scrollable).first);
      final p = tester.renderObject<RenderParagraph>(version);
      final text = p.text.toPlainText();
      double lineTop(int i) => p.getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1)).single.top;
      expect(lineTop(text.indexOf('·')), lineTop(text.indexOf('Versiya')), reason: 'the dot on the version\'s line');
    });
  }
}
