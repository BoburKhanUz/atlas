import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/widgets/lookly_block_button.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/l10n.dart';

const _key = Key('b');

ShapeBorder? _shape(WidgetTester tester) =>
    tester.widget<Material>(find.descendant(of: find.byKey(_key), matching: find.byType(Material)).first).shape;

void main() {
  setUpAll(loadAppFonts);

  Future<void> show(WidgetTester tester, Widget button) => tester.pumpWidget(
    MaterialApp(
      locale: testLocale,
      localizationsDelegates: testLocalizationsDelegates,
      supportedLocales: testSupportedLocales,
      home: Scaffold(
        body: Center(child: SizedBox(width: 350, child: button)),
      ),
    ),
  );

  testWidgets('filled: violet, softly rounded rectangle (not a pill), white label; taps once; at least 48 tall', (
    tester,
  ) async {
    var taps = 0;
    await show(tester, LooklyBlockButton(key: _key, label: 'Kod olish', onPressed: () => taps++));
    final material = tester.widget<Material>(
      find.descendant(of: find.byKey(_key), matching: find.byType(Material)).first,
    );
    expect(material.color, AtlasColors.accent);
    final shape = _shape(tester)! as RoundedRectangleBorder;
    expect(shape.borderRadius, AtlasRadii.control);
    expect(shape.side, BorderSide.none);
    expect(tester.widget<Text>(find.text('Kod olish')).style?.color, AtlasColors.onAccent);
    expect(tester.getSize(find.byKey(_key)).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(find.byKey(_key)).width, 350, reason: 'full width');
    await tester.tap(find.byKey(_key));
    expect(taps, 1);
  });

  testWidgets('outlined: white with a lavender border, ink label, the violet icon before it', (tester) async {
    await show(
      tester,
      LooklyBlockButton(
        key: _key,
        label: 'Email bilan kirish',
        glyph: LucideGlyph.mail,
        outlined: true,
        onPressed: () {},
      ),
    );
    final material = tester.widget<Material>(
      find.descendant(of: find.byKey(_key), matching: find.byType(Material)).first,
    );
    expect(material.color, AtlasColors.surface);
    final shape = _shape(tester)! as RoundedRectangleBorder;
    expect(shape.side.color, AtlasColors.lavenderLine);
    expect(tester.widget<Text>(find.text('Email bilan kirish')).style?.color, AtlasColors.textPrimary);
    final icon = tester.widget<LucideIcon>(find.byType(LucideIcon));
    expect(icon.glyph, LucideGlyph.mail);
    expect(icon.color, AtlasColors.accentBright);
    expect(
      tester.getTopRight(find.byType(LucideIcon)).dx,
      lessThan(tester.getTopLeft(find.text('Email bilan kirish')).dx),
      reason: 'the icon before the label',
    );
  });

  testWidgets('busy: a spinner, heard as in progress, taps ignored, no height jump', (tester) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    await show(tester, LooklyBlockButton(key: _key, label: 'Kod olish', onPressed: () => taps++));
    expect(
      tester.getSemantics(find.byKey(_key)),
      isSemantics(label: 'Kod olish', isButton: true, isEnabled: true, hasTapAction: true),
    );
    final idle = tester.getSize(find.byKey(_key)).height;
    await show(tester, LooklyBlockButton(key: _key, label: 'Kod olish', loading: true, onPressed: () => taps++));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester.getSemantics(find.byKey(_key)),
      isSemantics(label: 'Kod olish', value: 'bajarilmoqda', isButton: true, isEnabled: false),
    );
    await tester.tap(find.byKey(_key), warnIfMissed: false);
    expect(taps, 0);
    expect(tester.getSize(find.byKey(_key)).height, idle);
    expect(
      tester.widget<Opacity>(find.descendant(of: find.byKey(_key), matching: find.byType(Opacity))).opacity,
      1,
      reason: 'busy is not greyed out',
    );
    semantics.dispose();
  });

  testWidgets('disabled (no callback): faded, heard as disabled, taps ignored', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(
      tester,
      const LooklyBlockButton(key: _key, label: 'Email bilan kirish', outlined: true, onPressed: null),
    );
    expect(
      tester.getSemantics(find.byKey(_key)),
      isSemantics(label: 'Email bilan kirish', isButton: true, isEnabled: false),
    );
    expect(tester.widget<Opacity>(find.descendant(of: find.byKey(_key), matching: find.byType(Opacity))).opacity, 0.5);
    semantics.dispose();
  });

  testWidgets('narrow phone, text 1.6: the label stays one line, whole, right beside its icon', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        locale: testLocale,
        localizationsDelegates: testLocalizationsDelegates,
        supportedLocales: testSupportedLocales,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 280,
              child: LooklyBlockButton(
                key: _key,
                label: 'Email bilan kirish',
                glyph: LucideGlyph.mail,
                outlined: true,
                onPressed: () {},
              ),
            ),
          ),
        ),
      ),
    );
    final label = find.text('Email bilan kirish');
    expect(tester.getSize(label).height, lessThan(2 * 18 * 1.6), reason: 'one line');
    final labelBox = tester.getRect(find.ancestor(of: label, matching: find.byType(FittedBox)));
    final button = tester.getRect(find.byKey(_key));
    expect(labelBox.left, greaterThanOrEqualTo(button.left));
    expect(labelBox.right, lessThanOrEqualTo(button.right), reason: 'whole');
    expect(
      labelBox.left - tester.getRect(find.byType(LucideIcon)).right,
      lessThanOrEqualTo(AtlasSpacing.sm + 0.5),
      reason: 'the icon right before the label',
    );
  });
}
