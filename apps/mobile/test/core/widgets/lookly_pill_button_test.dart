import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The pill's own decoration (the first decorated box under it).
BoxDecoration _look(WidgetTester tester, Finder pill) =>
    tester.widget<DecoratedBox>(find.descendant(of: pill, matching: find.byType(DecoratedBox)).first).decoration
        as BoxDecoration;

void main() {
  Future<void> show(WidgetTester tester, Widget pill) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: Center(child: pill)),
    ),
  );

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
}
