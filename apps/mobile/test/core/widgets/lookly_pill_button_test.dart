import 'package:atlas_mobile/core/design/theme.dart';
import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/l10n.dart';

/// The button's own surface.
Material _look(WidgetTester tester) =>
    tester.widget<Material>(find.descendant(of: find.byType(LooklyPillButton), matching: find.byType(Material)).first);

BorderSide _outline(Material look) => (look.shape! as RoundedRectangleBorder).side;

void main() {
  setUpAll(loadAppFonts);

  Future<void> show(WidgetTester tester, Widget pill) => tester.pumpWidget(
    MaterialApp(
      locale: testLocale,
      localizationsDelegates: testLocalizationsDelegates,
      supportedLocales: testSupportedLocales,
      home: Scaffold(body: Center(child: pill)),
    ),
  );

  testWidgets('while busy a screen reader hears it as in progress, not just disabled', (tester) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    await show(tester, LooklyPillButton(key: const Key('p'), label: 'Saqlash', onPressed: () => taps++));
    expect(tester.getSemantics(find.byKey(const Key('p'))), isSemantics(label: 'Saqlash', isEnabled: true));
    await show(tester, LooklyPillButton(key: const Key('p'), label: 'Saqlash', loading: true, onPressed: () => taps++));
    expect(
      tester.getSemantics(find.byKey(const Key('p'))),
      isSemantics(label: 'Saqlash', value: 'bajarilmoqda', isButton: true, isEnabled: false),
    );
    await tester.tap(find.byKey(const Key('p')), warnIfMissed: false);
    expect(taps, 0);
    semantics.dispose();
  });

  testWidgets('a full-width pill with no icon (intro, update): taps once, at least 48 tall, and keeps its height '
      'while busy', (tester) async {
    var taps = 0;
    await show(
      tester,
      LooklyPillButton(key: const Key('p'), label: 'Yangilash', expand: true, onPressed: () => taps++),
    );
    await tester.tap(find.byKey(const Key('p')));
    expect(taps, 1);
    final idle = tester.getSize(find.byKey(const Key('p')));
    expect(idle.height, greaterThanOrEqualTo(48));
    await show(
      tester,
      LooklyPillButton(key: const Key('p'), label: 'Yangilash', expand: true, loading: true, onPressed: () => taps++),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.getSize(find.byKey(const Key('p'))).height, idle.height, reason: 'no layout jump');
  });

  testWidgets('singleLine: on a narrow pill at large text the label stays one line beside its icon, whole', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await show(
      tester,
      SizedBox(
        width: 240,
        child: LooklyPillButton(
          label: 'Suhbat boshlash',
          glyph: LucideGlyph.plus,
          expand: true,
          singleLine: true,
          onPressed: () {},
        ),
      ),
    );
    final label = find.text('Suhbat boshlash');
    final p = tester.renderObject<RenderParagraph>(label);
    expect(p.didExceedMaxLines, isFalse, reason: 'not cut');
    final tops = p
        .getBoxesForSelection(const TextSelection(baseOffset: 0, extentOffset: 'Suhbat boshlash'.length))
        .map((b) => b.top.round())
        .toSet();
    expect(tops, hasLength(1), reason: 'one line');
    final icon = tester.getRect(find.byType(LucideIcon));
    final text = tester.getRect(label);
    expect(text.left, greaterThan(icon.right), reason: 'beside the icon');
    expect((text.center.dy - icon.center.dy).abs(), lessThan(2), reason: 'on the same line as the icon');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the main button is solid violet with white text, 52 high (owner\'s canvas, 2026-12-30)', (tester) async {
    await show(tester, LooklyPillButton(key: const Key('p'), label: 'Saqlash', onPressed: () {}));
    final look = _look(tester);
    expect(look.color, AtlasColors.accent);
    expect(_outline(look), BorderSide.none);
    expect(tester.widget<Text>(find.text('Saqlash')).style?.color, AtlasColors.onAccent);
    expect(tester.getSize(find.byKey(const Key('p'))).height, 52);
  });

  testWidgets('the other button is white with an outline and dark text', (tester) async {
    await show(tester, LooklyPillButton(key: const Key('p'), label: 'Yana qo‘shish', filled: false, onPressed: () {}));
    final look = _look(tester);
    expect(look.color, AtlasColors.surface);
    expect(_outline(look).color, AtlasColors.outline);
    expect(tester.widget<Text>(find.text('Yana qo‘shish')).style?.color, AtlasColors.textPrimary);
  });

  testWidgets('a white button that is on is soft violet', (tester) async {
    await show(
      tester,
      LooklyPillButton(key: const Key('p'), label: 'Tanlandi', filled: false, selected: true, onPressed: () {}),
    );
    expect(_look(tester).color, AtlasColors.accentSoft);
  });

  testWidgets('accentGlyph: the icon of a white button is violet, its text stays dark', (tester) async {
    await show(
      tester,
      LooklyPillButton(label: 'Telegram', glyph: LucideGlyph.send, filled: false, accentGlyph: true, onPressed: () {}),
    );
    expect(tester.widget<LucideIcon>(find.byType(LucideIcon)).color, AtlasColors.accent);
    expect(tester.widget<Text>(find.text('Telegram')).style?.color, AtlasColors.textPrimary);
  });

  testWidgets('dense: 48 high, inside a card', (tester) async {
    await show(tester, LooklyPillButton(key: const Key('p'), label: 'Ochish', dense: true, onPressed: () {}));
    expect(tester.getSize(find.byKey(const Key('p'))).height, 48);
  });

  testWidgets('the danger button is red (an action that cannot be undone) with white text', (tester) async {
    await show(tester, LooklyPillButton(key: const Key('p'), label: 'O‘chirish', danger: true, onPressed: () {}));
    expect(_look(tester).color, AtlasColors.error);
    expect(tester.widget<Text>(find.text('O‘chirish')).style?.color, AtlasColors.onAccent);
  });

  testWidgets('a long label on a narrow pill at large text wraps rather than being cut', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        locale: testLocale,
        localizationsDelegates: testLocalizationsDelegates,
        supportedLocales: testSupportedLocales,
        theme: AtlasTheme.light(),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 280,
              child: LooklyPillButton(
                label: 'Hisobni butunlay o‘chirish',
                glyph: LucideGlyph.trash,
                danger: true,
                expand: true,
                onPressed: () {},
              ),
            ),
          ),
        ),
      ),
    );
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: find.text('Hisobni butunlay o‘chirish'), matching: find.byType(RichText)),
    );
    expect(paragraph.didExceedMaxLines, isFalse);
  });
}
