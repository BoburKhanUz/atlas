import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/fixtures.dart';
import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../outfits/outfit_fixtures.dart';
import '../stylist/stylist_fixtures.dart';
import 'profile_fixtures.dart';
import 'profile_screens_test.dart' show ProfileApp;

/// The Profile tab (the owner's mockup `design/m5-profile.png`) with the
/// app's real font.
void main() {
  setUpAll(loadAppFonts);

  void expectWhole(WidgetTester tester, Finder within, String where) {
    final paragraphs = find.descendant(of: within, matching: find.byType(RichText)).evaluate();
    expect(paragraphs, isNotEmpty, reason: '$where is on screen');
    for (final e in paragraphs) {
      final p = e.renderObject! as RenderParagraph;
      // The email may break at its invisible marks after "@" and "."
      // (the intrinsic width does not count them as breaks).
      if (p.text.toPlainText().contains('\u200B')) continue;
      expect(
        p.size.width,
        greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
        reason: '"${p.text.toPlainText()}" in $where: no word split',
      );
    }
  }

  /// A profile with 24 clothes, [saved] saved outfits and 5 conversations.
  Future<ProfileApp> open(
    WidgetTester tester, {
    int saved = 8,
    bool analysed = true,
    String? email,
    Map<String, Object?>? profile,
  }) async {
    final app = ProfileApp(tester);
    if (email != null) app.h.backend.handlers[P.profile] = (_) => JsonReply(200, profileJson(email: email));
    if (profile != null) app.h.backend.handlers[P.profile] = (_) => JsonReply(200, profile);
    app.h.backend.handlers[P.wardrobe] = (_) => JsonReply(200, {
      'items': [for (var i = 0; i < 24; i++) wardrobeItemJson()..['id'] = 'w$i'],
      'nextCursor': null,
    });
    app.h.backend.handlers[P.outfits] = (_) =>
        JsonReply(200, listJson([for (var i = 0; i < saved; i++) summaryJson('o$i')]));
    app.h.backend.handlers[P.conversations] = (_) =>
        JsonReply(200, conversationsJson(const ['c1', 'c2', 'c3', 'c4', 'c5']));
    if (analysed) app.h.backend.script(P.colorProfile, [JsonReply(200, analysedJson())]);
    await app.start();
    return app;
  }

  Finder page() => find.byType(Scrollable).first;

  for (final (w, h, top, bottom, scale) in [
    (390.0, 844.0, 47.0, 34.0, 1.0),
    (390.0, 844.0, 47.0, 34.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 1.0),
    (320.0, 568.0, 20.0, 0.0, 1.6),
  ]) {
    testWidgets('$w×$h at text $scale: every card whole, rows ≥ 48 pt, the end above the tab bar', (tester) async {
      tester.view.physicalSize = Size(w * 3, h * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester);
      expect(tester.takeException(), isNull);
      for (final key in ['profile.card', 'profile.stats', 'profile.color']) {
        final f = find.byKey(Key(key));
        await tester.scrollUntilVisible(f, 150, scrollable: page());
        expectWhole(tester, f, key);
      }
      for (final label in ['Uslub', 'Ranglar']) {
        final card = find.ancestor(of: find.text(label), matching: find.byType(Material)).first;
        await tester.scrollUntilVisible(find.text(label), 150, scrollable: page());
        expectWhole(tester, card, label);
      }
      for (final key in ['profile.edit', 'profile.privacy', 'profile.terms', 'profile.logout', 'profile.delete']) {
        final f = find.byKey(Key(key));
        await tester.scrollUntilVisible(f, 150, scrollable: page());
        expect(tester.getSize(f).height, greaterThanOrEqualTo(48), reason: key);
        expectWhole(tester, f, key);
      }
      await tester.drag(page(), const Offset(0, -8000));
      await tester.pump(const Duration(seconds: 1));
      final delete = tester.getRect(find.byKey(const Key('profile.delete')));
      final bar = tester.getRect(find.text('Profil').last);
      expect(delete.bottom, lessThanOrEqualTo(bar.top), reason: 'the last row ends above the tab bar');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the numbers: clothes, saved outfits, conversations, read as one phrase each', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    expect(find.bySemanticsLabel('24 kiyim'), findsOneWidget);
    expect(find.bySemanticsLabel('8 saqlangan obraz'), findsOneWidget);
    expect(find.bySemanticsLabel('5 suhbat'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a list the server caps at 50 reads "50+", never a wrong exact number', (tester) async {
    await open(tester, saved: 50);
    expect(
      find.descendant(of: find.byKey(const Key('profile.stats.saved')), matching: find.text('50+')),
      findsOneWidget,
    );
  });

  testWidgets('the documents in the same order as on About: terms, then privacy', (tester) async {
    await open(tester);
    final terms = find.byKey(const Key('profile.terms'));
    await tester.scrollUntilVisible(terms, 150, scrollable: page());
    expect(tester.getTopLeft(terms).dy, lessThan(tester.getTopLeft(find.byKey(const Key('profile.privacy'))).dy));
  });

  testWidgets('the account date and the colours that suit the user', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    // profileJson: created 2026-10-01T00:00Z.
    final local = DateTime.utc(2026, 10, 1).toLocal();
    final month = local.month == 10 ? 'oktabridan' : 'sentabridan';
    expect(find.text('Lookly bilan ${local.year}-yil $month beri'), findsOneWidget);
    // analysedJson: recommended olive, mustard, rust; neutral beige, tan.
    await tester.scrollUntilVisible(find.byKey(const Key('profile.color')), 150, scrollable: page());
    expect(
      find.bySemanticsLabel(RegExp('Sizga mos ranglar: Zaytun, Xantal, Zang rang, Bej, Och jigarrang')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('profile.color')),
        matching: find.byWidgetPredicate((w) => w is LucideIcon && w.glyph == LucideGlyph.palette),
      ),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('the completion card counts the birth date (M8.4): 4 / 5 without it, gone with it', (tester) async {
    await open(tester); // name, a style, colours and an analysed colour profile; no birth date
    final card = find.byKey(const Key('profile.completion'));
    expect(card, findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('Profil 80% to‘ldirilgan')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('4 / 5')), findsOneWidget);
    expect(
      find.descendant(
        of: card,
        matching: find.text(
          'Ism, tug‘ilgan sana, uslub, ranglar va rang profilini to‘ldiring. '
          'Uslub, ranglar va rang profili tavsiyalarni aniqroq qiladi.',
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('every step filled, the birth date too: no completion card', (tester) async {
    await open(tester, profile: profileJson(birthDate: '1998-03-15'));
    expect(find.byKey(const Key('profile.completion')), findsNothing);
  });

  testWidgets('only the birth date filled: 1 / 5, 20%', (tester) async {
    await open(
      tester,
      analysed: false,
      profile: profileJson(name: null, preferredStyles: const [], favoriteColors: const [], birthDate: '1998-03-15'),
    );
    final card = find.byKey(const Key('profile.completion'));
    expect(find.descendant(of: card, matching: find.text('1 / 5')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('Profil 20% to‘ldirilgan')), findsOneWidget);
  });

  testWidgets('not analysed yet: no colour dots, "Hali aniqlanmagan"', (tester) async {
    await open(tester, analysed: false);
    await tester.scrollUntilVisible(find.byKey(const Key('profile.color')), 150, scrollable: page());
    expect(
      find.descendant(of: find.byKey(const Key('profile.color')), matching: find.text('Hali aniqlanmagan')),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel(RegExp('^Sizga mos ranglar')), findsNothing);
  });

  for (final (w, h, top, bottom, scale) in [
    (390.0, 844.0, 47.0, 34.0, 1.0),
    (360.0, 740.0, 24.0, 16.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 1.6),
  ]) {
    for (final name in ['Aziza Karimova', 'Muhammadamin Abdurahmonov']) {
      testWidgets('$w×$h at text $scale: the name "$name" never breaks inside a word', (tester) async {
        tester.view.physicalSize = Size(w * 3, h * 3);
        tester.view.devicePixelRatio = 3;
        tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
        tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final app = ProfileApp(tester);
        app.h.backend.handlers[P.profile] = (_) => JsonReply(200, profileJson(name: name));
        await app.start();
        expect(tester.takeException(), isNull);
        final shown = find.descendant(of: find.byKey(const Key('profile.name')), matching: find.byType(RichText));
        final p = tester.renderObject<RenderParagraph>(shown);
        expect(p.text.toPlainText(), name);
        expect(
          p.size.width,
          greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
          reason: 'no word split across lines',
        );
      });
    }
  }

  testWidgets('390×844 at text 1.0: a name that fits keeps the card\'s 24 pt', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final app = ProfileApp(tester);
    app.h.backend.handlers[P.profile] = (_) => JsonReply(200, profileJson(name: 'Aziza Karimova'));
    await app.start();
    final p = tester.renderObject<RenderParagraph>(
      find.descendant(of: find.byKey(const Key('profile.name')), matching: find.byType(RichText)),
    );
    expect(p.text.style?.fontSize, 24);
  });

  for (final scale in [1.0, 1.6]) {
    testWidgets('320 pt at text $scale: a long email stays readable and whole (it wraps, it is not shrunk)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320 * 3, 640 * 3);
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, email: 'aziza.karimova.tashkent2026@gmail.com');
      final p = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.byKey(const Key('profile.email')), matching: find.byType(RichText)),
      );
      // The whole address, at the card's own size (16) times the user's scale.
      expect(p.text.toPlainText().replaceAll('\u200B', ''), 'aziza.karimova.tashkent2026@gmail.com');
      expect(p.text.style?.fontSize ?? (p.text as TextSpan).children?.first.style?.fontSize, 16);
      expect(p.didExceedMaxLines, isFalse);
    });
  }

  testWidgets('an account made by phone has no e-mail: the card shows its number instead', (tester) async {
    await open(tester, profile: profileJson(email: null, phone: '+998901234567'));
    expect(find.byKey(const Key('profile.email')), findsNothing);
    final phone = tester.widget<Text>(find.byKey(const Key('profile.phone')));
    expect(phone.data, '+998 90 123 45 67');
  });

  testWidgets('an e-mail account keeps showing its e-mail, even with a linked phone', (tester) async {
    await open(
      tester,
      profile: profileJson(email: 'a@test.local', phone: '+998901234567'),
    );
    expect(find.byKey(const Key('profile.email')), findsOneWidget);
    expect(find.byKey(const Key('profile.phone')), findsNothing);
  });

  testWidgets('pulling to refresh retries a number that failed to load', (tester) async {
    final app = ProfileApp(tester);
    var fail = true;
    app.h.backend.handlers[P.conversations] = (_) =>
        fail ? JsonReply(500, errorBody('INTERNAL')) : JsonReply(200, conversationsJson(const ['c1', 'c2']));
    await app.start();
    expect(find.descendant(of: find.byKey(const Key('profile.stats.chats')), matching: find.text('—')), findsOneWidget);
    fail = false;
    await tester.drag(page(), const Offset(0, 400));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.descendant(of: find.byKey(const Key('profile.stats.chats')), matching: find.text('2')), findsOneWidget);
  });
}
