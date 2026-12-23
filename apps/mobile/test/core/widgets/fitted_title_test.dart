import 'package:atlas_mobile/core/widgets/fitted_title.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/l10n.dart';

/// Android 14+ scales large text non-linearly: small type grows by more
/// than large type. This scaler adds a fixed amount on top of a factor.
class _NonLinear extends TextScaler {
  const _NonLinear();
  @override
  double scale(double fontSize) => fontSize * 1.3 + 8;
  @override
  double get textScaleFactor => 1.3;
}

void main() {
  setUpAll(loadAppFonts);

  Future<RenderParagraph> pump(WidgetTester tester, String text, double width, TextScaler scaler) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: testLocale,
        localizationsDelegates: testLocalizationsDelegates,
        supportedLocales: testSupportedLocales,
        home: MediaQuery(
          data: MediaQueryData(textScaler: scaler),
          child: Center(
            child: SizedBox(
              width: width,
              child: FittedTitle(
                text,
                style: const TextStyle(fontFamily: 'Manrope', fontSize: 28, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ),
      ),
    );
    return tester.renderObject<RenderParagraph>(find.byType(RichText));
  }

  for (final (name, scaler) in [('linear 1.6', const TextScaler.linear(1.6)), ('non-linear', const _NonLinear())]) {
    testWidgets('$name: the longest word fits; nothing is broken', (tester) async {
      final p = await pump(tester, 'Nima haqida gaplashamiz?', 200, scaler);
      expect(p.size.width, greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5));
    });
  }

  testWidgets('room enough: the size is left alone', (tester) async {
    await pump(tester, 'Nima haqida gaplashamiz?', 600, TextScaler.noScaling);
    expect(tester.widget<Text>(find.byType(Text)).style?.fontSize, 28);
  });

  testWidgets('a hyphenated word may break at its hyphen, so only its parts must fit', (tester) async {
    // "ob-havoga" breaks after "ob-": the title does not shrink for the whole.
    final whole = await pump(tester, 'ob-havoga', 120, TextScaler.noScaling);
    expect(tester.widget<Text>(find.byType(Text)).style?.fontSize, 28);
    expect(whole.size.width, lessThanOrEqualTo(120));
  });
}
