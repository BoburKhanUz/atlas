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
      expect(
        p.size.width,
        greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
        reason: '"${p.text.toPlainText()}" in $where: no word split',
      );
    }
  }

  /// A profile with 24 clothes, [saved] saved outfits and 5 conversations.
  Future<ProfileApp> open(WidgetTester tester, {int saved = 8, bool analysed = true}) async {
    final app = ProfileApp(tester);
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

  testWidgets('the account date and the colours that suit the user', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    // profileJson: created 2026-10-01T00:00Z.
    final local = DateTime.utc(2026, 10, 1).toLocal();
    final month = local.month == 10 ? 'oktabr' : 'sentabr';
    expect(find.text('Lookly bilan $month ${local.year} dan beri'), findsOneWidget);
    // analysedJson: recommended olive, mustard, rust; neutral beige, tan.
    await tester.scrollUntilVisible(find.byKey(const Key('profile.color')), 150, scrollable: page());
    expect(find.bySemanticsLabel('Sizga mos ranglar: Zaytun, Xantal, Zang rang, Bej, Och jigarrang'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('profile.color')),
        matching: find.byWidgetPredicate((w) => w is LucideIcon && w.glyph == LucideGlyph.palette),
      ),
      findsOneWidget,
    );
    semantics.dispose();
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
}
