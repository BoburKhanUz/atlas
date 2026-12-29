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
import '../../support/auth_look.dart';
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

  BoxDecoration pillLook(WidgetTester tester, Finder pill) =>
      tester.widget<DecoratedBox>(find.descendant(of: pill, matching: find.byType(DecoratedBox)).first).decoration
          as BoxDecoration;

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
    // Each field's icon drawn at the mockup's 24 pt (design/m5-sign-in.png), level with the label.
    for (final (key, label) in [('login.email', 'Email'), ('login.password', 'Parol')]) {
      final field = find.byKey(Key(key));
      final icon = find.descendant(of: field, matching: find.byType(LucideIcon)).first;
      expect(tester.getSize(icon), const Size(24, 24), reason: key);
      expect(
        tester.getCenter(icon).dy,
        moreOrLessEquals(tester.getCenter(find.descendant(of: field, matching: find.text(label))).dy, epsilon: 1),
        reason: key,
      );
    }
    expect(find.ancestor(of: find.text('Kirish').last, matching: find.byType(LooklyPillButton)), findsOneWidget);
    expect(find.byType(RoundIconButton), findsNothing, reason: 'the first screen has nowhere to go back to');
  });

  testWidgets('sign-in on a 390 pt phone (design/m5-sign-in.png): the wordmark as wide as the mockup\'s, a 40 pt '
      'title, lavender fields with a soft outline and dark text, the large "Kirish" pill', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await pumpSignedOut(tester);
    final screen = find.byType(LoginScreen);
    // The mockup's "Lookly" measures 132 pt across on its 390 pt phone.
    final name = find.descendant(of: find.byType(LooklyMark), matching: find.text('Lookly')).last;
    expect(tester.getSize(name).width, moreOrLessEquals(132, epsilon: 4));
    final title = tester.widget<Text>(find.descendant(of: screen, matching: find.text('Xush kelibsiz')));
    expect(title.style?.fontSize, 40);
    for (final key in ['login.email', 'login.password']) {
      final d = tester
          .widget<TextField>(find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField)))
          .decoration!;
      expect(d.fillColor, AtlasColors.authFieldFill, reason: key);
      expect((d.enabledBorder! as OutlineInputBorder).borderSide.color, AtlasColors.authFieldLine, reason: key);
      expect(d.labelStyle?.color, AtlasColors.authFieldText, reason: key);
      expect(tester.getSize(find.byKey(Key(key))).height, greaterThanOrEqualTo(52), reason: key);
    }
    // The mockup's pill: 56 pt tall, about 360 pt wide on its 390 pt phone.
    final kirish = find.byKey(const Key('login.submit'));
    expect(tester.getSize(kirish).height, greaterThanOrEqualTo(56));
    expect(tester.getSize(kirish).width, moreOrLessEquals(360, epsilon: 4));
    expect(pillLook(tester, kirish).gradient, AtlasColors.violetPill);

    await openForgot(tester);
    final forgotTitle = find.descendant(of: find.byType(ForgotPasswordScreen), matching: find.text('Parolni tiklash'));
    expect(tester.widget<Text>(forgotTitle).style?.fontSize, 40, reason: 'the reset screen is the same mockup');
    final send = find.byKey(const Key('forgot.submit'));
    expect(tester.getSize(send).height, greaterThanOrEqualTo(56));
    expect(pillLook(tester, send).gradient, AtlasColors.violetPill);
  });

  testWidgets('registration shares the sign-in\'s look: a 40 pt title, the 56 pt violet pill', (tester) async {
    useRoomyPhone(tester);
    await pumpSignedOut(tester);
    await openRegister(tester);
    await tester.ensureVisible(find.byKey(const Key('register.submit')));
    await tester.pump();
    expectAuthLook(tester, pillKey: 'register.submit');
  });

  testWidgets('on a short phone the title drops to 32 pt so the form starts within the first screen', (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 568 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await pumpSignedOut(tester);
    final title = tester.widget<Text>(
      find.descendant(of: find.byType(LoginScreen), matching: find.text('Xush kelibsiz')),
    );
    expect(title.style?.fontSize, 32);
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

  testWidgets('registration (design/m8-register-short.jpg): the logo row and the rack, labelled fields with no card '
      'and no name, one required consent box and two optional ones, "Davom etish", back to sign-in', (tester) async {
    await pumpSignedOut(tester);
    await openRegister(tester);
    final screen = find.byType(RegisterScreen);
    // The top: a plain back chevron and the Lookly logo on one row, the rack under them.
    final logo = find.byKey(const Key('register.logo'));
    expect(logo, findsOneWidget);
    expect(find.descendant(of: logo, matching: find.text('Lookly')), findsOneWidget);
    expect(find.descendant(of: screen, matching: find.byType(RoundIconButton)), findsNothing);
    final back = find.byKey(const Key('auth.back'));
    expect(tester.getCenter(back).dy, moreOrLessEquals(tester.getCenter(logo).dy, epsilon: 2));
    expect(tester.getSize(back).height, greaterThanOrEqualTo(48));
    final rack = find.byKey(const Key('register.illustration'));
    expect(rack, findsOneWidget);
    expect(tester.getTopLeft(rack).dy, greaterThan(tester.getBottomLeft(logo).dy));
    expect(tester.getTopLeft(find.text('Hisob yaratish')).dy, greaterThan(tester.getBottomLeft(rack).dy));
    expect(find.text('Bir daqiqada tayyor — birinchi obrazingiz sizni kutmoqda.'), findsOneWidget);
    // The fields on the page itself, each under its name; no name field.
    expect(find.descendant(of: screen, matching: find.byType(LooklyCard)), findsNothing);
    expect(find.byKey(const Key('register.name')), findsNothing);
    expect(find.text('Ism (ixtiyoriy)'), findsNothing);
    for (final (label, key) in [
      ('Email', 'register.email'),
      ('Parol', 'register.password'),
      ('Tug‘ilgan sana', 'register.birthDate'),
    ]) {
      final title = find.descendant(of: screen, matching: find.text(label));
      expect(title, findsOneWidget, reason: label);
      final field = find.byKey(Key(key));
      expect(tester.getBottomLeft(title).dy, lessThanOrEqualTo(tester.getTopLeft(field).dy), reason: '$label above');
      expect(tester.getTopLeft(field).dy - tester.getBottomLeft(title).dy, lessThan(16), reason: '$label close');
    }
    expect(find.text('Tug‘ilgan sanani tanlang'), findsOneWidget);
    // A screen reader reads each name as its field's own, once.
    final semantics = tester.ensureSemantics();
    for (final (label, key) in [('Email', 'register.email'), ('Parol', 'register.password')]) {
      expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
      final node = tester.getSemantics(find.descendant(of: find.byKey(Key(key)), matching: find.byType(EditableText)));
      expect(node.label, label, reason: '$label names the field itself');
      expect(node.getSemanticsData().flagsCollection.isTextField, isTrue, reason: '$label on the text field');
    }
    expect(find.bySemanticsLabel('Tug‘ilgan sana'), findsOneWidget);
    semantics.dispose();
    expect(
      glyphsIn(tester, RegisterScreen),
      containsAll({LucideGlyph.chevronLeft, LucideGlyph.mail, LucideGlyph.lock, LucideGlyph.calendar}),
    );
    expect(glyphsIn(tester, RegisterScreen), isNot(contains(LucideGlyph.userRound)));
    expect(find.byKey(const Key('password.rule.length')), findsOneWidget);
    final consentBox = find.descendant(of: find.byKey(const Key('register.consent')), matching: find.byType(Checkbox));
    expect(consentBox, findsOneWidget);
    expect(find.byType(Checkbox), findsNWidgets(3), reason: 'the two AI consents are asked for on their own');
    // The box beside the sentence's first line, not halfway down it.
    final sentence = find.descendant(of: find.byKey(const Key('register.consent')), matching: find.byType(RichText));
    expect(tester.getCenter(consentBox).dy, lessThan(tester.getTopLeft(sentence.first).dy + 30));
    final submit = find.byKey(const Key('register.submit'));
    expect(find.descendant(of: submit, matching: find.text('Davom etish')), findsOneWidget);
    expect(
      tester.getTopLeft(submit).dy,
      greaterThan(tester.getBottomLeft(find.byKey(const Key('register.consent'))).dy),
    );
    await tap(tester, back);
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('password reset: the envelope picture, the email on the card, back to sign-in', (tester) async {
    await pumpSignedOut(tester);
    await openForgot(tester);
    expect(glyphsIn(tester, ForgotPasswordScreen), {LucideGlyph.chevronLeft, LucideGlyph.mail});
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
