import 'package:atlas_mobile/core/widgets/lookly_tab_bar.dart';
import 'package:atlas_mobile/core/widgets/outfit_composition.dart';
import 'package:atlas_mobile/features/stylist/presentation/conversations_screen.dart' show conversationTime;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'stylist_fixtures.dart';
import 'stylist_screens_test.dart' show StylistApp;

/// The Stylist screens with the app's real font: the conversation, a new one
/// and the list.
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
    testWidgets('$w×$h at text $scale: messages, new chat and list whole; taps ≥ 48 pt', (tester) async {
      final app = await start(tester, w, h, top, bottom, scale);
      expect(tester.takeException(), isNull);
      final bar = tester.getRect(find.byType(LooklyTabBar));
      Rect input() => tester.getRect(find.byKey(const Key('chat.input')));
      expectWhole(tester, find.byKey(const Key('chat.messages')), 'the conversation');
      for (final k in ['stylist.chats', 'stylist.new']) {
        expect(tester.getSize(find.byKey(Key(k))), const Size(48, 48), reason: k);
      }
      expect(input().height, greaterThanOrEqualTo(52));
      expect(input().bottom, lessThanOrEqualTo(bar.top), reason: 'the tab bar does not cover the box');
      expect(tester.getSize(find.byKey(const Key('chat.send'))), const Size(44, 44));
      // The placeholder whole, no "…"; on a narrow phone it shrinks a little.
      final hint = find.text('Stilistga yozing');
      expect(tester.renderObject<RenderParagraph>(hint).didExceedMaxLines, isFalse);

      // A new conversation: the title, the suggestions, the notes.
      await app.openNewChat();
      expect(tester.takeException(), isNull);
      expectWhole(tester, find.byKey(const Key('chat.empty')), 'the new conversation');
      final scroll = find.descendant(of: find.byKey(const Key('chat.empty')), matching: find.byType(Scrollable)).first;
      final suggestion = find.byKey(const Key('chat.suggestion.0'));
      await tester.scrollUntilVisible(suggestion, 100, scrollable: scroll);
      expect(tester.getSize(suggestion).height, greaterThanOrEqualTo(48));
      expectWhole(tester, suggestion, 'a suggestion');
      final note = find.byKey(const Key('chat.disclosure'));
      await tester.scrollUntilVisible(note, 100, scrollable: scroll);
      expect(tester.renderObject<RenderParagraph>(note).didExceedMaxLines, isFalse);

      // The list.
      await app.openList();
      expect(tester.takeException(), isNull);
      expectWhole(tester, find.byKey(const Key('stylist.conversation.c1')), 'a conversation');
      expect(tester.getSize(find.byKey(const Key('chats.back'))), const Size(48, 48));
    });
  }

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

  for (final (w, h, top, bottom, scale) in [
    (390.0, 844.0, 47.0, 34.0, 1.0),
    (390.0, 844.0, 47.0, 34.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 1.0),
    (320.0, 568.0, 20.0, 0.0, 1.6),
  ]) {
    testWidgets(
      '$w×$h at text $scale: an answer\'s outfit, its two buttons and the quick replies whole; taps ≥ 48 pt',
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
        await app.readAgain();
        expect(tester.takeException(), isNull);
        final clothes = find.byKey(const Key('chat.clothes.m1'));
        await tester.scrollUntilVisible(clothes, 100, scrollable: find.byType(Scrollable).first);
        // Each tile inside the screen's gutters.
        final row = tester.getRect(clothes);
        expect(row.left, greaterThanOrEqualTo(16));
        expect(row.right, lessThanOrEqualTo(w - 16));
        expect(find.descendant(of: clothes, matching: find.byType(OutfitComposition)), findsOneWidget);
        for (final (key, label) in [('chat.save.m1', 'Saqlash'), ('chat.view.m1', 'Ko‘rish')]) {
          final button = find.byKey(Key(key));
          await tester.ensureVisible(button);
          await tester.pump();
          expect(tester.getSize(button).height, greaterThanOrEqualTo(48), reason: key);
          expect(tester.getRect(button).right, lessThanOrEqualTo(w - 16), reason: key);
          expectWhole(tester, button, label);
          final words = tester.renderObject<RenderParagraph>(find.descendant(of: button, matching: find.text(label)));
          expect(words.didExceedMaxLines, isFalse, reason: label);
        }
        final replies = find.byKey(const Key('chat.quickReplies'));
        expect(replies, findsOneWidget);
        expect(tester.getSize(find.byKey(const Key('chat.quickReply.0'))).height, greaterThanOrEqualTo(48));
        expectWhole(tester, find.byKey(const Key('chat.quickReply.0')), 'a quick reply');
        expect(
          tester.getRect(find.byKey(const Key('chat.input'))).bottom,
          lessThanOrEqualTo(tester.getRect(find.byType(LooklyTabBar)).top),
        );
      },
    );
  }
}
