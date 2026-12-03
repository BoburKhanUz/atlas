import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/widgets/lookly_card.dart';
import 'package:atlas_mobile/core/widgets/lookly_mark.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:atlas_mobile/core/widgets/round_icon_button.dart';
import 'package:atlas_mobile/features/auth/presentation/forgot_password_screen.dart';
import 'package:atlas_mobile/features/auth/presentation/login_screen.dart';
import 'package:atlas_mobile/features/auth/presentation/register_screen.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import 'forgot_password_test.dart' show pumpSignedOut, settle, tap;

/// Sign-in, registration and the password reset (the owner's mockup
/// `design/m5-sign-in.png`), with the app's real font.
void main() {
  setUpAll(loadAppFonts);

  Future<void> openRegister(WidgetTester tester) async {
    await tap(tester, find.byKey(const Key('login.toRegister')));
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(find.byType(RegisterScreen), findsOneWidget);
  }

  Future<void> openForgot(WidgetTester tester) async {
    await tap(tester, find.byKey(const Key('login.forgot')));
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(find.byType(ForgotPasswordScreen), findsOneWidget);
  }

  Set<LucideGlyph> glyphsIn(WidgetTester tester, Type screen) => {
    for (final i in tester.widgetList<LucideIcon>(
      find.descendant(of: find.byType(screen), matching: find.byType(LucideIcon)),
    ))
      i.glyph,
  };

  void expectWhole(WidgetTester tester, Type screen, String where) {
    for (final e in find.descendant(of: find.byType(screen), matching: find.byType(RichText)).evaluate()) {
      final p = e.renderObject! as RenderParagraph;
      expect(
        p.size.width,
        greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
        reason: '"${p.text.toPlainText()}" on $where: no word split',
      );
    }
  }

  testWidgets('sign-in: the mark, the fields on a white card with Lucide icons, the violet pill', (tester) async {
    await pumpSignedOut(tester);
    final screen = find.byType(LoginScreen);
    expect(find.descendant(of: screen, matching: find.byType(LooklyMark)), findsOneWidget);
    final backdrop = find.descendant(
      of: screen,
      matching: find.byWidgetPredicate(
        (w) => w is DecoratedBox && (w.decoration as BoxDecoration?)?.gradient == AtlasColors.homeBackdrop,
      ),
    );
    expect(backdrop, findsOneWidget, reason: 'the approved screens\' backdrop');
    final card = find.descendant(of: screen, matching: find.byType(LooklyCard));
    expect(find.descendant(of: card, matching: find.byKey(const Key('login.email'))), findsOneWidget);
    expect(find.descendant(of: card, matching: find.byKey(const Key('login.password'))), findsOneWidget);
    expect(glyphsIn(tester, LoginScreen), {LucideGlyph.mail, LucideGlyph.lock, LucideGlyph.eye});
    // Each field's icon drawn at its 22 pt size, level with the label.
    for (final (key, label) in [('login.email', 'Email'), ('login.password', 'Parol')]) {
      final field = find.byKey(Key(key));
      final icon = find.descendant(of: field, matching: find.byType(LucideIcon)).first;
      expect(tester.getSize(icon), const Size(22, 22), reason: key);
      expect(
        tester.getCenter(icon).dy,
        moreOrLessEquals(tester.getCenter(find.descendant(of: field, matching: find.text(label))).dy, epsilon: 1),
        reason: key,
      );
    }
    expect(find.ancestor(of: find.text('Kirish').last, matching: find.byType(LooklyPillButton)), findsOneWidget);
    expect(find.byType(RoundIconButton), findsNothing, reason: 'the first screen has nowhere to go back to');
  });

  testWidgets('the eye shows the password and turns into "eye-off"', (tester) async {
    await pumpSignedOut(tester);
    EditableText field() => tester.widget<EditableText>(
      find.descendant(of: find.byKey(const Key('login.password')), matching: find.byType(EditableText)),
    );
    expect(field().obscureText, isTrue);
    await tap(tester, find.byKey(const Key('password.visibility')));
    expect(field().obscureText, isFalse);
    expect(glyphsIn(tester, LoginScreen), contains(LucideGlyph.eyeOff));
    expect(find.byTooltip('Parolni yashirish'), findsOneWidget);
  });

  testWidgets('registration: the fields and the birth date on the card, one consent box below, back to sign-in', (
    tester,
  ) async {
    await pumpSignedOut(tester);
    await openRegister(tester);
    expect(
      glyphsIn(tester, RegisterScreen),
      containsAll({LucideGlyph.userRound, LucideGlyph.mail, LucideGlyph.lock, LucideGlyph.calendar}),
    );
    final card = find.descendant(of: find.byType(RegisterScreen), matching: find.byType(LooklyCard));
    for (final key in ['register.name', 'register.email', 'register.password', 'register.birthDate']) {
      expect(
        find.descendant(of: card, matching: find.byKey(Key(key))),
        findsOneWidget,
        reason: key,
      );
    }
    expect(find.descendant(of: card, matching: find.byKey(const Key('password.rule.length'))), findsOneWidget);
    expect(find.descendant(of: card, matching: find.byKey(const Key('register.consent'))), findsNothing);
    expect(find.byType(Checkbox), findsOneWidget, reason: 'the 18+ box is gone');
    // The box beside the sentence's first line, not halfway down it.
    final sentence = find.descendant(of: find.byKey(const Key('register.consent')), matching: find.byType(RichText));
    expect(tester.getCenter(find.byType(Checkbox)).dy, lessThan(tester.getTopLeft(sentence.first).dy + 30));
    expect(tester.getTopLeft(find.byKey(const Key('register.consent'))).dy, greaterThan(tester.getBottomLeft(card).dy));
    await tap(tester, find.byKey(const Key('auth.back')));
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('password reset: the key tile, the email on the card, back to sign-in', (tester) async {
    await pumpSignedOut(tester);
    await openForgot(tester);
    expect(glyphsIn(tester, ForgotPasswordScreen), {LucideGlyph.chevronLeft, LucideGlyph.keyRound, LucideGlyph.mail});
    final card = find.descendant(of: find.byType(ForgotPasswordScreen), matching: find.byType(LooklyCard));
    expect(find.descendant(of: card, matching: find.byKey(const Key('forgot.email'))), findsOneWidget);
    await tap(tester, find.byKey(const Key('auth.back')));
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  for (final (w, h, top, bottom, scale) in [
    (390.0, 844.0, 47.0, 34.0, 1.0),
    (390.0, 844.0, 47.0, 34.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 1.0),
    (320.0, 568.0, 20.0, 0.0, 1.6),
  ]) {
    testWidgets('$w×$h at text $scale: nothing cut, targets ≥ 48 pt, the end reachable', (tester) async {
      tester.view.physicalSize = Size(w * 3, h * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      Future<void> check(Type screen, List<String> targets, String last) async {
        expect(tester.takeException(), isNull);
        expectWhole(tester, screen, '$screen');
        for (final key in targets) {
          final f = find.byKey(Key(key));
          await tester.ensureVisible(f);
          await tester.pump();
          final size = tester.getSize(f);
          expect(size.height, greaterThanOrEqualTo(48), reason: key);
          expect(size.width, greaterThanOrEqualTo(48), reason: key);
        }
        final end = find.byKey(Key(last));
        await tester.ensureVisible(end);
        await tester.pump();
        final r = tester.getRect(end);
        expect(r.bottom, lessThanOrEqualTo(h - bottom), reason: '$last above the bottom edge');
        expect(r.top, greaterThanOrEqualTo(top), reason: '$last below the status bar');
      }

      await pumpSignedOut(tester);
      // The form starts within the first screen: the mark shrinks on a short
      // screen or at large text.
      expect(
        tester.getRect(find.byKey(const Key('login.email'))).bottom,
        lessThanOrEqualTo(h - bottom),
        reason: 'the email field visible',
      );
      await check(LoginScreen, [
        'login.submit',
        'login.forgot',
        'login.toRegister',
        'password.visibility',
      ], 'login.toRegister');

      await openForgot(tester);
      await check(ForgotPasswordScreen, ['auth.back', 'forgot.submit', 'forgot.toLogin'], 'forgot.toLogin');
      await tap(tester, find.byKey(const Key('auth.back')));
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);

      await openRegister(tester);
      await check(RegisterScreen, [
        'auth.back',
        'register.birthDate',
        'register.submit',
        'register.toLogin',
        'register.consent',
      ], 'register.toLogin');

      // The birth date picker: the wheels and "Tayyor" fit, nothing cut.
      await tap(tester, find.byKey(const Key('register.birthDate')));
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(tester.takeException(), isNull);
      final sheet = find.byKey(const Key('birthDate.sheet'));
      expect(sheet, findsOneWidget);
      for (final e in find.descendant(of: sheet, matching: find.byType(RichText)).evaluate()) {
        final p = e.renderObject! as RenderParagraph;
        if (!p.attached || p.size.isEmpty) continue;
        expect(
          p.size.width,
          greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
          reason: '"${p.text.toPlainText()}" in the picker',
        );
      }
      final done = find.byKey(const Key('birthDate.done'));
      await tester.ensureVisible(done);
      await tester.pump();
      expect(tester.getSize(done).height, greaterThanOrEqualTo(48));
      expect(tester.getRect(done).bottom, lessThanOrEqualTo(h - bottom), reason: '"Tayyor" above the bottom edge');
    });
  }
}
