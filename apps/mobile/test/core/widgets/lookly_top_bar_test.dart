import 'package:atlas_mobile/core/design/theme.dart';
import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/widgets/lookly_top_bar.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:atlas_mobile/core/widgets/round_icon_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/l10n.dart';

/// The pushed pages' top bar (Legal, Profile edit, Delete account, Colour
/// profile, Selfie, Outfit, About) with the app's real font.
void main() {
  setUpAll(loadAppFonts);

  Future<void> pump(WidgetTester tester, double w, double scale, String title, {int actions = 0}) async {
    tester.view.physicalSize = Size(w * 3, 800 * 3);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        locale: testLocale,
        localizationsDelegates: testLocalizationsDelegates,
        supportedLocales: testSupportedLocales,
        theme: AtlasTheme.light(),
        home: Scaffold(
          body: SafeArea(
            child: LooklyTopBar(
              title: title,
              backKey: const Key('bar.back'),
              onBack: () {},
              actionSlots: actions == 0 ? 1 : actions,
              actions: [
                for (var i = 0; i < actions; i++)
                  RoundIconButton(
                    key: Key('bar.action.$i'),
                    glyph: LucideGlyph.pencil,
                    label: 'Tahrirlash',
                    onPressed: () {},
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // The longest titles the pushed pages carry.
  const titles = ['Maxfiylik siyosati', 'Hisobni o‘chirish', 'Profilni tahrirlash', 'Foydalanish shartlari'];

  for (final (w, scale) in [(360.0, 1.6), (320.0, 1.6)]) {
    for (final title in titles) {
      testWidgets('$w pt at text $scale: "$title" keeps clear of the back button and stays centred', (tester) async {
        await pump(tester, w, scale, title);
        final back = tester.getRect(find.byKey(const Key('bar.back')));
        final drawn = tester.getRect(find.text(title));
        expect(
          drawn.left - back.right,
          greaterThanOrEqualTo(AtlasSpacing.xs - 0.5),
          reason: 'room between the back button and the title',
        );
        expect(drawn.center.dx, moreOrLessEquals(w / 2, epsilon: 1), reason: 'centred on the screen');
        expect(drawn.right, lessThanOrEqualTo(w - back.right + 0.5), reason: 'the same room on the right');
      });
    }

    testWidgets('$w pt at text $scale: with two buttons on the right the title keeps clear of both sides', (
      tester,
    ) async {
      await pump(tester, w, scale, 'Obraz', actions: 2);
      final back = tester.getRect(find.byKey(const Key('bar.back')));
      final first = tester.getRect(find.byKey(const Key('bar.action.0')));
      final drawn = tester.getRect(find.text('Obraz'));
      expect(drawn.left - back.right, greaterThanOrEqualTo(AtlasSpacing.xs - 0.5));
      expect(first.left - drawn.right, greaterThanOrEqualTo(AtlasSpacing.xs - 0.5));
    });
  }

  testWidgets('390 pt at text 1.0: titles keep their full size (nothing changes on a regular phone)', (tester) async {
    for (final title in titles) {
      await pump(tester, 390, 1.0, title);
      final drawn = tester.getRect(find.text(title));
      final laidOut = tester.getSize(find.text(title));
      expect(drawn.width, moreOrLessEquals(laidOut.width, epsilon: 0.5), reason: '$title not shrunk');
      expect(drawn.center.dx, moreOrLessEquals(195, epsilon: 1), reason: '$title centred');
    }
  });
}
