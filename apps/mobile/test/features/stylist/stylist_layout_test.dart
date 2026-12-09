import 'package:atlas_mobile/core/widgets/lookly_card.dart';
import 'package:atlas_mobile/core/widgets/lookly_tab_bar.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:atlas_mobile/core/widgets/stylist_avatar.dart';
import 'package:atlas_mobile/features/stylist/presentation/stylist_screen.dart' show conversationTime;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'stylist_fixtures.dart';
import 'stylist_screens_test.dart' show StylistApp;

/// The Stylist screens (the owner's mockup `design/m5-stylist.png`) with the
/// app's real font: the list, a new conversation and one with messages.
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

  Future<StylistApp> start(WidgetTester tester, double w, double h, double top, double bottom, double scale) async {
    tester.view.physicalSize = Size(w * 3, h * 3);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
    tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final app = StylistApp(tester);
    await app.start();
    return app;
  }

  for (final (w, h, top, bottom, scale) in [
    (390.0, 844.0, 47.0, 34.0, 1.0),
    (390.0, 844.0, 47.0, 34.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 1.0),
    (320.0, 568.0, 20.0, 0.0, 1.6),
  ]) {
    testWidgets('$w×$h at text $scale: list, new chat and messages whole; taps ≥ 48 pt', (tester) async {
      final app = await start(tester, w, h, top, bottom, scale);
      expect(tester.takeException(), isNull);
      // The list: the violet intro and a conversation.
      final intro = find.ancestor(of: find.text('Shaxsiy stilistingiz'), matching: find.byType(Container)).first;
      expectWhole(tester, intro, 'the intro');
      expectWhole(tester, find.byKey(const Key('stylist.conversation.c1')), 'a conversation');
      expect(tester.getSize(find.byKey(const Key('stylist.new'))).height, greaterThanOrEqualTo(48));

      // A new conversation: the title, the suggestions and the composer.
      await app.openNewChat();
      expect(tester.takeException(), isNull);
      expectWhole(tester, find.byKey(const Key('chat.empty')), 'the new conversation');
      final suggestion = find.byKey(const Key('chat.suggestion.0'));
      await tester.scrollUntilVisible(suggestion, 100, scrollable: find.byType(Scrollable).first);
      expect(tester.getSize(suggestion).height, greaterThanOrEqualTo(48));
      expectWhole(tester, suggestion, 'a suggestion');
      expect(tester.getSize(find.byKey(const Key('chat.send'))), const Size(52, 52));
      expect(tester.getSize(find.byKey(const Key('chat.back'))), const Size(48, 48));
      expect(tester.getSize(find.byKey(const Key('chat.occasion.work'))).height, greaterThanOrEqualTo(48));
      if (scale <= 1.3) {
        expectWhole(tester, find.byKey(const Key('chat.disclosure')), 'the disclosure');
      } else {
        // Folded to one line with large text; the compact composer test
        // checks it whole after a tap.
        expect(tester.widget<Text>(find.byKey(const Key('chat.disclosure'))).maxLines, 1);
      }
      // The composer above the bottom edge.
      expect(tester.getRect(find.byKey(const Key('chat.input'))).bottom, lessThanOrEqualTo(h - bottom));

      // A conversation with messages: both bubbles whole, each with its time.
      await app.tap(find.byKey(const Key('chat.back')));
      await tester.pump(const Duration(seconds: 2));
      await app.tap(find.byKey(const Key('stylist.conversation.c1')));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(tester.takeException(), isNull);
      for (final t in ['Salom', 'Assalomu alaykum!']) {
        final bubble = find.ancestor(of: find.text(t), matching: find.byType(Container)).first;
        expectWhole(tester, bubble, t);
      }
      expect(find.text('15:00'), findsNothing, reason: 'times are local clock times');
    });
  }

  Future<void> openThread(WidgetTester tester, StylistApp app) async {
    await app.tap(find.byKey(const Key('stylist.conversation.c1')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
  }

  const note = 'Stilist suhbatda aytgan afzalliklaringizni eslab qolishi mumkin.';

  for (final (w, h, top, bottom) in [
    (390.0, 844.0, 47.0, 34.0),
    (360.0, 740.0, 24.0, 16.0),
    (320.0, 568.0, 20.0, 0.0),
  ]) {
    testWidgets('$w×$h at text 1.6: a compact composer — the note on one line, whole on a tap; the '
        'placeholder whole; the conversation keeps most of the screen', (tester) async {
      final app = await start(tester, w, h, top, bottom, 1.6);
      await openThread(tester, app);
      expect(tester.takeException(), isNull);

      // The note: one line, ending in "…", read whole by screen readers.
      final disclosure = find.byKey(const Key('chat.disclosure'));
      expect(tester.widget<Text>(disclosure).maxLines, 1);
      expect(tester.renderObject<RenderParagraph>(disclosure).didExceedMaxLines, isTrue);
      final semantics = tester.ensureSemantics();
      expect(find.bySemanticsLabel(RegExp(RegExp.escape(note))), findsOneWidget);
      semantics.dispose();

      // No pencil: its room goes to the placeholder, which shows whole (no
      // "…"). On the narrowest phone it shrinks a little (about 10% at
      // 320 pt), never below its size at text 1.3 (measured as drawn).
      final input = find.ancestor(of: find.byKey(const Key('chat.input')), matching: find.byType(LooklyCard)).first;
      expect(
        find.descendant(
          of: input,
          matching: find.byWidgetPredicate((w) => w is LucideIcon && w.glyph == LucideGlyph.pencil),
        ),
        findsNothing,
      );
      final hint = find.text('Stilistga yozing…');
      final laidOut = tester.renderObject<RenderParagraph>(hint);
      expect(laidOut.didExceedMaxLines, isFalse);
      expect(
        tester.getRect(hint).width,
        greaterThanOrEqualTo(laidOut.size.width * 1.3 / 1.6),
        reason: 'not smaller than at text 1.3',
      );
      if (w >= 360) expect(tester.getRect(hint).width, closeTo(laidOut.size.width, 0.5), reason: 'not shrunk');

      // The composer (the occasions, the input, the note with its 48 pt
      // toggle) within a third of the screen (it took about 40% before):
      // the conversation keeps the rest.
      final composerTop = tester.getRect(find.byKey(const Key('chat.occasion.none'))).top;
      final composerBottom = tester.getRect(find.byKey(const Key('chat.disclosure.toggle'))).bottom;
      expect(composerBottom - composerTop, lessThanOrEqualTo(h / 3));

      // A tap shows the whole note; another folds it again. The toggle is 48 pt.
      final toggle = find.byKey(const Key('chat.disclosure.toggle'));
      expect(tester.getSize(toggle).height, greaterThanOrEqualTo(48));
      await app.tap(toggle);
      expect(tester.widget<Text>(disclosure).maxLines, isNull);
      expect(tester.renderObject<RenderParagraph>(disclosure).didExceedMaxLines, isFalse);
      expectWhole(tester, disclosure, 'the whole note');
      expect(tester.getRect(disclosure).bottom, lessThanOrEqualTo(h - bottom), reason: 'on screen');
      await app.tap(toggle);
      expect(tester.widget<Text>(disclosure).maxLines, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('390×844 at text 1.0: the composer as in the mockup — the whole note, the pencil, nothing to tap', (
    tester,
  ) async {
    final app = await start(tester, 390, 844, 47, 34, 1.0);
    await openThread(tester, app);
    final disclosure = find.byKey(const Key('chat.disclosure'));
    expect(tester.widget<Text>(disclosure).maxLines, isNull);
    expect(tester.renderObject<RenderParagraph>(disclosure).didExceedMaxLines, isFalse);
    expect(find.textContaining('eslab qolishi mumkin'), findsOneWidget);
    expect(find.byKey(const Key('chat.disclosure.toggle')), findsNothing);
    final input = find.ancestor(of: find.byKey(const Key('chat.input')), matching: find.byType(LooklyCard)).first;
    expect(
      find.descendant(
        of: input,
        matching: find.byWidgetPredicate((w) => w is LucideIcon && w.glyph == LucideGlyph.pencil),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a conversation\'s messages show their time on the phone\'s clock', (tester) async {
    final app = StylistApp(tester);
    await app.start();
    await app.tap(find.byKey(const Key('stylist.conversation.c1')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    // conversationJson: m0 at 10:00 UTC, m1 at 10:01 UTC.
    String local(int minute) {
      final t = DateTime.utc(2026, 10, 5, 10, minute).toLocal();
      return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    }

    expect(find.text(local(0)), findsOneWidget);
    expect(find.text(local(1)), findsOneWidget);
    expect(find.byType(LooklyCard), findsWidgets);
  });

  test('conversation times: today the clock, yesterday "Kecha", else the day', () {
    // Worked out by hand on the phone's local clock.
    final now = DateTime(2026, 12, 2, 18, 30);
    expect(conversationTime(DateTime(2026, 12, 2, 9, 5), now), '09:05');
    expect(conversationTime(DateTime(2026, 12, 1, 23, 59), now), 'Kecha');
    expect(conversationTime(DateTime(2026, 11, 28, 12), now), '28-noyabr');
    expect(conversationTime(DateTime(2025, 11, 28, 12), now), '28-noyabr, 2025');
    // Across a daylight-saving change (a 23-hour day where the phone uses
    // one), yesterday is still "Kecha": days are counted, not hours.
    expect(conversationTime(DateTime(2026, 3, 29, 9), DateTime(2026, 3, 30, 10)), 'Kecha');
    expect(conversationTime(DateTime(2026, 3, 28, 9), DateTime(2026, 3, 30, 10)), '28-mart');
  });

  const fullIntro = 'Garderobingiz va ob-havoni biladi. Tadbir, ranglar yoki xarid haqida so‘rang.';
  Finder introCard() => find.ancestor(of: find.text('Shaxsiy stilistingiz'), matching: find.byType(Container)).first;

  for (final (w, h, top, bottom) in [
    (390.0, 844.0, 47.0, 34.0),
    (360.0, 740.0, 24.0, 16.0),
    (320.0, 568.0, 20.0, 0.0),
  ]) {
    testWidgets('$w×$h at text 1.6: a compact intro — a smaller picture, one sentence (read whole); the first '
        'conversation in view above the tab bar; "Yangi suhbat" kept', (tester) async {
      final semantics = tester.ensureSemantics();
      await start(tester, w, h, top, bottom, 1.6);
      expect(tester.takeException(), isNull);
      final avatar = find.descendant(of: introCard(), matching: find.byType(StylistAvatar));
      expect(tester.getSize(avatar).width, lessThanOrEqualTo(48));
      expect(find.text('Garderobingiz va ob-havoni biladi.'), findsOneWidget);
      expect(find.text(fullIntro), findsNothing);
      // The card is read as one node: the title, then the whole description.
      expect(
        find.bySemanticsLabel(RegExp(RegExp.escape(fullIntro))),
        findsOneWidget,
        reason: 'screen readers get the whole description',
      );
      expectWhole(tester, introCard(), 'the intro');
      // Without scrolling, the first conversation's title is whole above the tab bar.
      final title = tester.getRect(
        find.descendant(of: find.byKey(const Key('stylist.conversation.c1')), matching: find.text('Suhbat c1')),
      );
      final bar = tester.getRect(
        find.descendant(of: find.byType(LooklyTabBar), matching: find.byType(ClipRRect)).first,
      );
      expect(title.top, greaterThanOrEqualTo(tester.getRect(introCard()).bottom));
      expect(title.bottom, lessThanOrEqualTo(bar.top), reason: 'the list is in view on the first screen');
      expect(find.byKey(const Key('stylist.new')), findsOneWidget);
      expect(find.bySemanticsLabel('Yangi suhbat'), findsOneWidget);
      semantics.dispose();
    });
  }

  for (final scale in [1.0, 1.3]) {
    testWidgets('320×568 at text $scale: the full intro, and the first conversation still in view above the tab bar', (
      tester,
    ) async {
      await start(tester, 320, 568, 20, 0, scale);
      expect(tester.takeException(), isNull);
      final title = tester.getRect(
        find.descendant(of: find.byKey(const Key('stylist.conversation.c1')), matching: find.text('Suhbat c1')),
      );
      final bar = tester.getRect(
        find.descendant(of: find.byType(LooklyTabBar), matching: find.byType(ClipRRect)).first,
      );
      expect(title.top, greaterThanOrEqualTo(tester.getRect(introCard()).bottom));
      expect(title.bottom, lessThanOrEqualTo(bar.top), reason: 'the list is in view on the first screen');
    });
  }

  testWidgets('390×844 at text 1.0: the intro as in the mockup — the 72 pt picture and the whole description', (
    tester,
  ) async {
    await start(tester, 390, 844, 47, 34, 1.0);
    final avatar = find.descendant(of: introCard(), matching: find.byType(StylistAvatar));
    expect(tester.getSize(avatar), const Size(72, 72));
    expect(find.text(fullIntro), findsOneWidget);
  });

  testWidgets('"Yangi suhbat" stays reachable when the list fails to load', (tester) async {
    final app = StylistApp(tester);
    app.h.backend.handlers[P.conversations] = (_) => JsonReply(500, errorBody('INTERNAL'));
    await app.start();
    expect(find.byKey(const Key('stylist.new')), findsOneWidget);
  });

  testWidgets('at the end of the list, the last conversation ends above "Yangi suhbat"', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
    addTearDown(tester.view.reset);
    final app = StylistApp(tester);
    app.h.backend.handlers[P.conversations] = (_) =>
        JsonReply(200, conversationsJson([for (var i = 0; i < 9; i++) 'c$i']));
    await app.start();
    final page = find
        .ancestor(of: find.byKey(const Key('stylist.conversation.c0')), matching: find.byType(Scrollable))
        .first;
    await tester.drag(page, const Offset(0, -6000));
    await app.settle();
    final last = tester.getRect(find.byKey(const Key('stylist.conversation.c8')));
    final fab = tester.getRect(find.byKey(const Key('stylist.new')));
    expect(last.bottom, lessThanOrEqualTo(fab.top));
  });

  for (final scale in [1.0, 1.6]) {
    testWidgets('320×568 at text $scale with the keyboard open and a long draft: nothing overflows', (tester) async {
      tester.view.physicalSize = const Size(320 * 3, 568 * 3);
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final app = StylistApp(tester);
      await app.start();
      await app.openNewChat();
      await app.type(List.filled(8, 'Bugun ishga nima kiyay').join('\n'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 260 * 3);
      await app.settle();
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.byKey(const Key('chat.send'))).bottom, lessThanOrEqualTo(568 - 260));
    });
  }

  testWidgets('a tap on the input card (the pencil) puts the cursor in the input', (tester) async {
    final app = StylistApp(tester);
    await app.start();
    await app.openNewChat();
    final input = tester.widget<TextField>(find.byKey(const Key('chat.input')));
    expect(input.focusNode!.hasFocus, isFalse);
    final pencil = find.ancestor(
      of: find.byWidgetPredicate((w) => w is LucideIcon && w.glyph == LucideGlyph.pencil),
      matching: find.byType(LooklyCard),
    );
    await tester.tapAt(tester.getTopLeft(pencil) + const Offset(10, 10));
    await tester.pump();
    expect(input.focusNode!.hasFocus, isTrue);
  });

  for (final (w, h, top, bottom, scale) in [
    (390.0, 844.0, 47.0, 34.0, 1.0),
    (390.0, 844.0, 47.0, 34.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 1.0),
    (320.0, 568.0, 20.0, 0.0, 1.6),
  ]) {
    testWidgets(
      '$w×$h at text $scale: an answer\'s clothes, the save button and the quick replies whole; taps ≥ 48 pt',
      (tester) async {
        final app = await start(tester, w, h, top, bottom, scale);
        app.h.backend.handlers['${P.conversations}/c1'] = (_) => JsonReply(
          200,
          conversationJson(
            'c1',
            const [('user', 'Nima kiyay?'), ('assistant', 'Shu obraz.')],
            shown: {1: (outfitItemsJson(), answerOutfitJson(canSave: true))},
          ),
        );
        await openThread(tester, app);
        expect(tester.takeException(), isNull);
        final clothes = find.byKey(const Key('chat.clothes.m1'));
        await tester.scrollUntilVisible(clothes, 100, scrollable: find.byType(Scrollable).first);
        // Each tile inside the screen's gutters.
        final row = tester.getRect(clothes);
        expect(row.left, greaterThanOrEqualTo(16));
        expect(row.right, lessThanOrEqualTo(w - 16));
        for (final name in ['Oq futbolka', 'To‘q ko‘k jinsi', 'Oq krossovka']) {
          expect(find.descendant(of: clothes, matching: find.text(name)), findsOneWidget);
        }
        // Each name whole: no word split, nothing cut off.
        expectWhole(tester, clothes, 'the clothes');
        for (final e in find.descendant(of: clothes, matching: find.byType(RichText)).evaluate()) {
          final p = e.renderObject! as RenderParagraph;
          expect(p.didExceedMaxLines, isFalse, reason: '"${p.text.toPlainText()}" is cut off');
        }
        final save = find.byKey(const Key('chat.save.m1'));
        await tester.scrollUntilVisible(save, 100, scrollable: find.byType(Scrollable).first);
        expect(tester.getSize(save).height, greaterThanOrEqualTo(48));
        expect(tester.getRect(save).right, lessThanOrEqualTo(w - 16));
        expectWhole(tester, save, 'the save button');
        final replies = find.byKey(const Key('chat.quickReplies'));
        expect(replies, findsOneWidget);
        expect(tester.getSize(find.byKey(const Key('chat.quickReply.0'))).height, greaterThanOrEqualTo(48));
        expectWhole(tester, find.byKey(const Key('chat.quickReply.0')), 'a quick reply');
        // The composer stays above the bottom edge.
        expect(tester.getRect(find.byKey(const Key('chat.input'))).bottom, lessThanOrEqualTo(h - bottom));
      },
    );
  }
}
