import 'package:atlas_mobile/core/design/theme.dart';
import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/widgets/lookly_notice.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/l10n.dart';

/// The one amber notice (M5.21): its look, its actions and their states,
/// what a screen reader hears, and its size on a small phone with large text.
void main() {
  setUpAll(loadAppFonts);

  const message =
      'Saqlash holati noma’lum: javob kelmadi, server uni saqlagan bo‘lishi mumkin. “Saqlanganlar”ni tekshiring.';
  var taps = 0;

  Widget notice({bool liveRegion = false, bool disabled = false, bool compact = false}) => LooklyNotice(
    key: const Key('n'),
    message: message,
    liveRegion: liveRegion,
    compact: compact,
    actions: [
      LooklyNoticeAction(
        key: const Key('a1'),
        label: 'Qayta tekshirish',
        glyph: LucideGlyph.refresh,
        onPressed: () => taps++,
      ),
      LooklyNoticeAction(key: const Key('a2'), label: 'Yana saqlash', onPressed: disabled ? null : () => taps++),
      // The longest word the app puts in a notice's pill, beside its icon.
      LooklyNoticeAction(key: const Key('a3'), label: 'Saqlanganlar', glyph: LucideGlyph.bookmark, onPressed: () {}),
    ],
  );

  Future<void> pump(WidgetTester tester, Widget child, {double width = 390, double scale = 1}) async {
    tester.view.physicalSize = Size(width * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        locale: testLocale,
        localizationsDelegates: testLocalizationsDelegates,
        supportedLocales: testSupportedLocales,
        // The app's theme: its font (Manrope) is the one measured.
        theme: AtlasTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(padding: const EdgeInsets.all(AtlasSpacing.screen), child: child),
        ),
      ),
    );
  }

  testWidgets('the amber card, the alert circle, amber text, full-width white pills under it', (tester) async {
    await pump(tester, notice());
    final box = tester.widget<DecoratedBox>(
      find.descendant(of: find.byKey(const Key('n')), matching: find.byType(DecoratedBox)).first,
    );
    final decoration = box.decoration as BoxDecoration;
    expect(decoration.color, AtlasColors.warningSoft);
    expect(decoration.borderRadius, AtlasRadii.card);
    final icon = tester.widget<LucideIcon>(find.byType(LucideIcon).first);
    expect((icon.glyph, icon.color), (LucideGlyph.circleAlert, AtlasColors.warning));
    final text = tester.widget<Text>(find.text(message));
    expect(text.style?.color, AtlasColors.warning);
    expect(text.style?.fontWeight, isNot(FontWeight.w600), reason: 'regular, as the approved notices');
    final card = tester.getRect(find.byKey(const Key('n')));
    final textRect = tester.getRect(find.text(message));
    Rect? above;
    for (final k in ['a1', 'a2', 'a3']) {
      expect(tester.widget<LooklyPillButton>(find.byKey(Key(k))).filled, isFalse, reason: k);
      final r = tester.getRect(find.byKey(Key(k)));
      expect(r.height, greaterThanOrEqualTo(48), reason: k);
      expect(r.width, closeTo(card.width - 2 * AtlasSpacing.md, 0.5), reason: '$k: full width');
      expect(r.top, greaterThan((above ?? textRect).bottom), reason: '$k: under the text, in the given order');
      above = r;
    }
  });

  testWidgets('the screen\'s own icon; inside a card, the inner corner and less padding', (tester) async {
    await pump(
      tester,
      const LooklyNotice(key: Key('n'), message: message, glyph: LucideGlyph.circleHelp, compact: true),
    );
    final icon = tester.widget<LucideIcon>(find.byType(LucideIcon).first);
    expect((icon.glyph, icon.color), (LucideGlyph.circleHelp, AtlasColors.warning));
    final box = tester.widget<DecoratedBox>(
      find.descendant(of: find.byKey(const Key('n')), matching: find.byType(DecoratedBox)).first,
    );
    expect((box.decoration as BoxDecoration).borderRadius, const BorderRadius.all(Radius.circular(AtlasCards.inner)));
    final card = tester.getRect(find.byKey(const Key('n')));
    expect(tester.getRect(find.byType(LucideIcon).first).left - card.left, closeTo(AtlasSpacing.sm, 0.5));
  });

  testWidgets('an action taps; a disabled one does not and is read as disabled', (tester) async {
    final semantics = tester.ensureSemantics();
    taps = 0;
    await pump(tester, notice(disabled: true));
    await tester.tap(find.byKey(const Key('a1')));
    await tester.tap(find.byKey(const Key('a2')), warnIfMissed: false);
    expect(taps, 1);
    expect(
      tester.getSemantics(find.byKey(const Key('a2'))),
      isSemantics(label: 'Yana saqlash', isButton: true, hasEnabledState: true, isEnabled: false),
    );
    semantics.dispose();
  });

  testWidgets('announced when asked (the result of something the user did)', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, notice(liveRegion: true));
    expect(tester.getSemantics(find.text(message)), isSemantics(isLiveRegion: true, label: message));
    await pump(tester, notice());
    expect(tester.getSemantics(find.text(message)), isSemantics(isLiveRegion: false, label: message));
    semantics.dispose();
  });

  // The screen's width, and the room inside the outfit card on a 320 pt
  // phone (the narrowest place a notice with actions sits, compact there).
  for (final (w, scale, host) in [(390.0, 1.0, null), (320.0, 1.6, null), (320.0, 1.6, 256.0)]) {
    testWidgets('$w pt at text $scale${host == null ? '' : ' in $host pt'}: every word whole, nothing cut, the pills '
        'inside the card', (tester) async {
      await pump(
        tester,
        host == null
            ? notice()
            : Center(
                child: SizedBox(width: host, child: notice(compact: true)),
              ),
        width: w,
        scale: scale,
      );
      expect(tester.takeException(), isNull);
      for (final e in find.descendant(of: find.byKey(const Key('n')), matching: find.byType(RichText)).evaluate()) {
        final p = e.renderObject! as RenderParagraph;
        expect(p.didExceedMaxLines, isFalse, reason: '${p.text.toPlainText()}: cut');
        expect(
          p.size.width,
          greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
          reason: p.text.toPlainText(),
        );
      }
      final card = tester.getRect(find.byKey(const Key('n')));
      for (final k in ['a1', 'a2', 'a3']) {
        final r = tester.getRect(find.byKey(Key(k)));
        expect(card.left <= r.left && r.right <= card.right, isTrue, reason: '$k $r in $card');
      }
    });
  }
}
