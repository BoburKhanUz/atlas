import 'package:atlas_mobile/core/design/theme.dart';
import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';

/// The pill's own decoration (the first decorated box under it).
BoxDecoration _look(WidgetTester tester, Finder pill) =>
    tester.widget<DecoratedBox>(find.descendant(of: pill, matching: find.byType(DecoratedBox)).first).decoration
        as BoxDecoration;

void main() {
  setUpAll(loadAppFonts);

  Future<void> show(WidgetTester tester, Widget pill) => tester.pumpWidget(
    MaterialApp(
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

  testWidgets('the secondary pill is white with no outline, as in the mockups (owner, 2026-12-03)', (tester) async {
    await show(tester, LooklyPillButton(key: const Key('p'), label: 'Yana qo‘shish', filled: false, onPressed: () {}));
    final look = _look(tester, find.byKey(const Key('p')));
    expect(look.border, isNull);
    expect(look.color, AtlasColors.surface);
    expect(look.gradient, isNull);
    expect(look.boxShadow, AtlasShadows.tile, reason: 'a soft shadow lifts it off the haze');
  });

  testWidgets('a secondary pill that is on (a given like) is soft violet, also without an outline', (tester) async {
    await show(
      tester,
      LooklyPillButton(key: const Key('p'), label: 'Yoqdi', filled: false, selected: true, onPressed: () {}),
    );
    final look = _look(tester, find.byKey(const Key('p')));
    expect(look.border, isNull);
    expect(look.color, AtlasColors.accentSoft);
  });

  testWidgets('the main pill keeps its violet gradient', (tester) async {
    await show(tester, LooklyPillButton(key: const Key('p'), label: 'Saqlash', onPressed: () {}));
    final look = _look(tester, find.byKey(const Key('p')));
    expect(look.gradient, AtlasColors.violetCard);
    expect(look.border, isNull);
  });

  testWidgets('the danger pill is red (an action that cannot be undone), white text, no outline', (tester) async {
    await show(tester, LooklyPillButton(key: const Key('p'), label: 'O‘chirish', danger: true, onPressed: () {}));
    final look = _look(tester, find.byKey(const Key('p')));
    expect(look.gradient, AtlasColors.dangerCard);
    expect(look.border, isNull);
    final label = tester.widget<Text>(find.text('O‘chirish'));
    expect(label.style?.color, AtlasColors.onAccent);
  });

  testWidgets('a long label on a narrow pill at large text wraps rather than being cut', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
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
