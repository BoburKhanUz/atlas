import 'package:atlas_mobile/core/widgets/lookly_card.dart';
import 'package:atlas_mobile/features/stylist/presentation/stylist_screen.dart' show conversationTime;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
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
      expect(tester.getSize(find.byKey(const Key('chat.event.work'))).height, greaterThanOrEqualTo(48));
      expectWhole(tester, find.byKey(const Key('chat.disclosure')), 'the disclosure');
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
  });
}
