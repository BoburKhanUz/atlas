import 'package:atlas_mobile/core/app_policy/app_policy.dart';
import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/profile/options.dart';
import 'package:atlas_mobile/core/widgets/lookly_choice_pill.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:atlas_mobile/features/onboarding/presentation/onboarding_screen.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import 'onboarding_screen_test.dart' show pumpOnboarding, tapKey;

/// The steps' choices: (section key, chip key prefix, how many).
final _sections = {
  'style': [('style.like', StyleOption.values.length), ('style.dislike', StyleOption.values.length)],
  'profile': [('profile.gender', GenderOption.values.length), ('profile.fit', FitOption.values.length)],
  'colors': [('color.like', ColorOption.values.length), ('color.dislike', ColorOption.values.length)],
};

/// Onboarding (the owner's mockup `design/m5-onboarding.png`) with the app's
/// real font, on a common phone and a small one, at text 1.0 and the cap of
/// 1.6: every step's header, title, cards and choices whole, each choice a
/// 48 pt target inside the screen, the main button always on screen above
/// the home indicator.
void main() {
  setUpAll(loadAppFonts);

  /// No text on the screen is split inside a word or cut by a line limit.
  void expectWhole(WidgetTester tester, String step) {
    final screen = find.byType(OnboardingScreen);
    for (final e in find.descendant(of: screen, matching: find.byType(RichText)).evaluate()) {
      final p = e.renderObject! as RenderParagraph;
      final text = p.text.toPlainText();
      expect(p.didExceedMaxLines, isFalse, reason: '"$text" in $step: cut');
      expect(
        p.size.width,
        greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
        reason: '"$text" in $step: no word split',
      );
    }
  }

  for (final (w, h, top, bottom, scale) in [
    (390.0, 844.0, 47.0, 34.0, 1.0),
    (390.0, 844.0, 47.0, 34.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 1.0),
    (320.0, 568.0, 20.0, 0.0, 1.6),
  ]) {
    group('$w×$h at text $scale', () {
      Future<void> open(WidgetTester tester, {FakeReply? patchReply}) async {
        tester.view.physicalSize = Size(w * 3, h * 3);
        tester.view.devicePixelRatio = 3;
        tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
        tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpOnboarding(tester, patchReply: patchReply);
      }

      /// [key] on screen without scrolling, 48 pt tall, above the home
      /// indicator and inside the side margins.
      void expectPinned(WidgetTester tester, String key) {
        final r = tester.getRect(find.byKey(Key(key)));
        expect(r.height, greaterThanOrEqualTo(48 - 0.01), reason: key);
        expect(r.bottom, lessThanOrEqualTo(h - bottom + 0.5), reason: '$key above the home indicator');
        expect(r.top, greaterThanOrEqualTo(top), reason: key);
        expect(r.left, greaterThanOrEqualTo(AtlasSpacing.screen - 0.5), reason: key);
        expect(r.right, lessThanOrEqualTo(w - AtlasSpacing.screen + 0.5), reason: key);
      }

      /// The header: back (except on the welcome), "Qadam N / 5", the
      /// progress and "O‘tkazib yuborish", all within the top row.
      void expectHeader(WidgetTester tester, int n, {required bool back}) {
        expect(find.text('Qadam $n / 5', findRichText: true), findsOneWidget, reason: 'step $n');
        final skip = tester.getRect(find.byKey(const Key('onboarding.skipAll')));
        expect(skip.height, greaterThanOrEqualTo(48 - 0.01));
        expect(skip.top, greaterThanOrEqualTo(top));
        expect(skip.right, lessThanOrEqualTo(w));
        if (back) {
          final b = tester.getRect(find.byKey(const Key('onboarding.back')));
          expect(b.width, moreOrLessEquals(48, epsilon: 0.01));
          expect(b.height, moreOrLessEquals(48, epsilon: 0.01));
          expect(b.top, greaterThanOrEqualTo(top));
          expect(b.left, greaterThanOrEqualTo(0));
        } else {
          expect(find.byKey(const Key('onboarding.back')), findsNothing, reason: 'nothing to go back to');
        }
        final progress = tester.getRect(find.byKey(const Key('onboarding.progress')));
        expect(progress.left, greaterThanOrEqualTo(0));
        expect(progress.right, lessThanOrEqualTo(skip.left + 0.5), reason: 'beside "O‘tkazib yuborish"');
      }

      /// The step's title centred on the screen.
      void expectTitle(WidgetTester tester, String title) {
        final r = tester.getRect(find.text(title));
        expect(r.center.dx, moreOrLessEquals(w / 2, epsilon: 1), reason: title);
      }

      /// Every choice of [step] a 48 pt target inside its card and the screen.
      Future<void> expectChoices(WidgetTester tester, String step) async {
        for (final (prefix, count) in _sections[step]!) {
          final card = find.byKey(Key('onboarding.section.$prefix'));
          expect(card, findsOneWidget, reason: prefix);
          for (var i = 0; i < count; i++) {
            final pill = find.byKey(Key('$prefix.$i'));
            expect(
              find.descendant(of: card, matching: pill),
              findsOneWidget,
              reason: '$prefix.$i in its card',
            );
            await tester.ensureVisible(pill);
            await tester.pump();
            final r = tester.getRect(pill);
            expect(r.height, greaterThanOrEqualTo(48 - 0.01), reason: '$prefix.$i: a 48 pt target');
            expect(r.width, greaterThanOrEqualTo(48 - 0.01), reason: '$prefix.$i: a 48 pt target');
            expect(r.left, greaterThanOrEqualTo(AtlasSpacing.screen - 0.5), reason: '$prefix.$i: inside');
            expect(r.right, lessThanOrEqualTo(w - AtlasSpacing.screen + 0.5), reason: '$prefix.$i: inside');
          }
        }
      }

      testWidgets('every step: header, title, cards and choices whole; the main button on screen', (tester) async {
        await open(tester);

        // 1: welcome.
        expect(tester.takeException(), isNull);
        expectHeader(tester, 1, back: false);
        expectTitle(tester, 'Shaxsiy stilistingizga xush kelibsiz');
        expectWhole(tester, 'welcome');
        expectPinned(tester, 'onboarding.next');
        expect(find.byKey(const Key('onboarding.skipStep')), findsNothing);

        // 2: style; 3: profile; 4: colours.
        for (final (n, step, title) in [
          (2, 'style', 'Uslubingiz'),
          (3, 'profile', 'Siz uchun'),
          (4, 'colors', 'Ranglar'),
        ]) {
          await tapKey(tester, 'onboarding.next');
          expect(tester.takeException(), isNull, reason: step);
          expectHeader(tester, n, back: true);
          await tester.ensureVisible(find.text(title));
          await tester.pump();
          expectTitle(tester, title);
          expectWhole(tester, step);
          expectPinned(tester, 'onboarding.next');
          expectPinned(tester, 'onboarding.skipStep');
          await expectChoices(tester, step);
          expectPinned(tester, 'onboarding.next');
        }

        // 5: finish.
        await tapKey(tester, 'onboarding.next');
        expect(tester.takeException(), isNull);
        expectHeader(tester, 5, back: true);
        expectTitle(tester, 'Hammasi tayyor');
        expectWhole(tester, 'finish');
        expectPinned(tester, 'onboarding.finish');
        expectPinned(tester, 'onboarding.finishToWardrobe');
      });

      testWidgets('a failed save: the reason and "Qayta urinish" whole, on screen', (tester) async {
        await open(tester, patchReply: JsonReply(500, errorBody('INTERNAL')));
        await tapKey(tester, 'onboarding.next');
        await tapKey(tester, 'style.like.0'); // something to send
        for (var i = 0; i < 3; i++) {
          await tapKey(tester, 'onboarding.next');
        }
        await tapKey(tester, 'onboarding.finish');
        expect(find.byKey(const Key('onboarding.error')), findsOneWidget);
        expect(find.text('Qayta urinish'), findsOneWidget);
        expect(tester.takeException(), isNull);
        expectWhole(tester, 'failed');
        expectPinned(tester, 'onboarding.finish');
        final error = tester.getRect(find.byKey(const Key('onboarding.error')));
        expect(error.top, greaterThanOrEqualTo(top));
        expect(error.bottom, lessThanOrEqualTo(tester.getRect(find.byKey(const Key('onboarding.finish'))).top));
      });
    });
  }

  for (final (w, h, scale) in [
    (390.0, 844.0, 1.0),
    (390.0, 844.0, 1.6),
    (360.0, 740.0, 1.6),
    (320.0, 568.0, 1.0),
    (320.0, 568.0, 1.6),
  ]) {
    testWidgets('$w×$h at text $scale: the colours step keeps the limit\'s number and "ta" on one line', (
      tester,
    ) async {
      tester.view.physicalSize = Size(w * 3, h * 3);
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpOnboarding(tester);
      for (var i = 0; i < 3; i++) {
        await tapKey(tester, 'onboarding.next');
      }
      final p = tester.renderObject<RenderParagraph>(find.textContaining('ko‘pi bilan'));
      final text = p.text.toPlainText();
      final number = text.indexOf('20');
      final ta = text.indexOf('ta)', number);
      expect(number, isNonNegative);
      expect(ta, greaterThan(number));
      double lineTop(int i) => p.getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1)).single.top;
      expect(lineTop(ta), lineTop(number), reason: '"20 ta)." on one line, no "ta)." alone');
    });
  }

  testWidgets('the welcome as in the mockup: the logo, the picture, the title and the text centred', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await pumpOnboarding(tester);
    final logo = tester.getRect(find.byKey(const Key('onboarding.logo')));
    final picture = tester.getRect(find.byKey(const Key('onboarding.illustration')));
    final title = tester.getRect(find.text('Shaxsiy stilistingizga xush kelibsiz'));
    final body = tester.getRect(find.textContaining('Bir necha savol'));
    expect(logo.center.dx, moreOrLessEquals(195, epsilon: 1));
    expect(picture.center.dx, moreOrLessEquals(195, epsilon: 1));
    expect(body.center.dx, moreOrLessEquals(195, epsilon: 1));
    expect(logo.bottom, lessThanOrEqualTo(picture.top));
    expect(picture.bottom, lessThanOrEqualTo(title.top));
    expect(title.bottom, lessThanOrEqualTo(body.top));
    expect(picture.height, greaterThanOrEqualTo(180), reason: 'a large picture on a common phone');
    // The picture's weather pill is not empty: it says "+18°", as on the
    // intro slide, inside the pill's place on the picture.
    final label = find.descendant(of: find.byKey(const Key('onboarding.illustration')), matching: find.text('+18°'));
    expect(label, findsOneWidget);
    final box = tester.getRect(label);
    expect(box.left, greaterThan(picture.left + picture.width * 0.6));
    expect(box.bottom, lessThan(picture.top + picture.height * 0.3));
  });

  testWidgets('the like and dislike cards carry a thumbs up and a thumbs down', (tester) async {
    await pumpOnboarding(tester);
    await tapKey(tester, 'onboarding.next');
    Iterable<LucideGlyph> glyphs(String key) => tester
        .widgetList<LucideIcon>(
          find.descendant(of: find.byKey(Key('onboarding.section.$key')), matching: find.byType(LucideIcon)),
        )
        .map((i) => i.glyph);
    expect(glyphs('style.like'), contains(LucideGlyph.thumbsUp));
    expect(glyphs('style.dislike'), contains(LucideGlyph.thumbsDown));
    expect(
      find.descendant(of: find.byKey(const Key('onboarding.section.style.like')), matching: find.text('Yoqadi')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byKey(const Key('onboarding.section.style.dislike')), matching: find.text('Yoqmaydi')),
      findsOneWidget,
    );
    await tapKey(tester, 'onboarding.next');
    await tapKey(tester, 'onboarding.next');
    expect(glyphs('color.like'), contains(LucideGlyph.thumbsUp));
    expect(glyphs('color.dislike'), contains(LucideGlyph.thumbsDown));
  });

  testWidgets('no selfie is promised while the colour profile is off (as the app ships)', (tester) async {
    await pumpOnboarding(tester);
    for (var i = 0; i < 3; i++) {
      await tapKey(tester, 'onboarding.next');
    }
    expect(find.byKey(const Key('onboarding.section.color.dislike'), skipOffstage: false), findsOneWidget);
    expect(find.textContaining('elfi', skipOffstage: false), findsNothing);
  });

  testWidgets('the colour profile on: the selfie note sits in the dislike card, after its colours', (tester) async {
    await pumpOnboarding(tester);
    ProviderScope.containerOf(tester.element(find.byType(OnboardingScreen)))
        .read(featureSwitchesProvider.notifier)
        .apply(const AppFeatures(colorProfile: true));
    for (var i = 0; i < 3; i++) {
      await tapKey(tester, 'onboarding.next');
    }
    final note = find.descendant(
      of: find.byKey(const Key('onboarding.section.color.dislike')),
      matching: find.text('Selfi orqali rang tahlili keyinroq Profil bo‘limida bo‘ladi.'),
    );
    expect(note, findsOneWidget);
    await tester.ensureVisible(note);
    await tester.pumpAndSettle();
    final last = 'color.dislike.${ColorOption.values.length - 1}';
    expect(tester.getRect(note).top, greaterThanOrEqualTo(tester.getRect(find.byKey(Key(last))).bottom));
  });

  testWidgets('choices are the shared choice pills, with swatches for colours', (tester) async {
    await pumpOnboarding(tester);
    await tapKey(tester, 'onboarding.next');
    expect(tester.widget(find.byKey(const Key('style.like.0'))), isA<LooklyChoicePill>());
    expect(tester.widget<LooklyChoicePill>(find.byKey(const Key('style.like.0'))).swatch, isNull);
    await tapKey(tester, 'onboarding.next');
    await tapKey(tester, 'onboarding.next');
    final navy = tester.widget<LooklyChoicePill>(find.byKey(Key('color.like.${ColorOption.navy.index}')));
    expect(navy.label, 'To‘q ko‘k');
    expect(navy.swatch, const Color(0xFF1E2A4A), reason: 'navy from the colour list');
  });

  testWidgets('screen readers: the step and the progress as one line; back, skip and the choices named', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpOnboarding(tester);
    expect(find.bySemanticsLabel('Qadam 1 / 5'), findsOneWidget);
    await tapKey(tester, 'onboarding.next');
    expect(find.bySemanticsLabel('Qadam 2 / 5'), findsOneWidget);
    expect(
      tester.getSemantics(find.byKey(const Key('onboarding.back'))),
      matchesSemantics(label: 'Orqaga', isButton: true, hasTapAction: true, isEnabled: true, hasEnabledState: true),
    );
    expect(
      tester.getSemantics(find.byKey(const Key('onboarding.skipAll'))),
      matchesSemantics(
        label: 'O‘tkazib yuborish',
        isButton: true,
        hasTapAction: true,
        isEnabled: true,
        hasEnabledState: true,
        isFocusable: true,
        hasFocusAction: true,
      ),
    );
    expect(find.bySemanticsLabel('Yoqadi'), findsOneWidget);
    expect(find.bySemanticsLabel('Yoqmaydi'), findsOneWidget);
    expect(find.bySemanticsLabel('Kundalik'), findsNWidgets(2), reason: 'once in each card');
    semantics.dispose();
  });
}
